.text
.globl spark_cfldt

spark_cfldt:
    # Arguments:
    # rdi = n (long)
    # rsi = q (const double *)
    # xmm0 = dx (double)
    # xmm1 = cfl (double)
    
    push rbp
    mov rbp, rsp
    push rbx
    
    # Calculate inv = 1.0 / dx
    movsd xmm2, [rip + .one - .]
    divsd xmm2, xmm0
    
    # Initialize maxrate = 0.0
    xorpd xmm3, xmm3
    
    # Loop initialization
    xor rax, rax
    
.loop:
    cmp rax, rdi
    jge .loop_end
    
    # c = q + 7*i
    mov rcx, rax
    imul rcx, 7
    shl rcx, 3
    add rcx, rsi
    
    # u = abs(c[VELX])
    movsd xmm4, [rcx + 8]
    movapd xmm5, xmm4
    andpd xmm5, [rip + .absmask - .]
    
    # Calculate sqrt(c[GAMC] * c[PRES] / c[DENS])
    movsd xmm6, [rcx + 40]  # c[GAMC]
    movsd xmm7, [rcx + 32]  # c[PRES]
    mulsd xmm6, xmm7
    movsd xmm7, [rcx]       # c[DENS]
    divsd xmm6, xmm7
    sqrtsd xmm6, xmm6
    
    # rate = (u + sqrt(...)) * inv
    addsd xmm5, xmm6
    mulsd xmm5, xmm2
    
    # if (rate * cfl > maxrate * cfl) maxrate = rate
    movsd xmm6, xmm5
    mulsd xmm6, xmm1
    movsd xmm7, xmm3
    mulsd xmm7, xmm1
    comisd xmm6, xmm7
    jbe .skip_update
    movsd xmm3, xmm5
    
.skip_update:
    inc rax
    jmp .loop
    
.loop_end:
    # Return cfl / maxrate if maxrate != 0.0, else DBL_MAX
    xorpd xmm4, xmm4
    comisd xmm3, xmm4
    je .return_dbmax
    
    movsd xmm0, xmm1
    divsd xmm0, xmm3
    jmp .return
    
.return_dbmax:
    movsd xmm0, [rip + .dbmax - .]
    
.return:
    pop rbx
    pop rbp
    ret

.section .rodata
.align 8
.one:
    .double 1.0
.absmask:
    .quad 0x7fffffffffffffff
.dbmax:
    .double 1.7976931348623157e+308
