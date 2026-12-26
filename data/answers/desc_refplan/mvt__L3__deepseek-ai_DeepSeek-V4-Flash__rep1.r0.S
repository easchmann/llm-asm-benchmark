    .text
    .globl mvt
    .type mvt, @function

mvt:
    # System V: n = rdi, x1 = rsi, x2 = rdx, y_1 = rcx, y_2 = r8, A = r9
    test %rdi, %rdi
    jle .Ldone                    # n <= 0 guard (though n >= 1 per spec)
    
    mov %rdi, %r10                # i = 0
    xor %r10d, %r10d
    mov %rdi, %rax
    and $~3, %rax                 # rax = n & -4
    
.Lrow_loop:
    cmp %r10, %rdi                # while i < n
    jge .Lrow_loop_end
    
    # Broadcast y_2[i] to ymm3
    vbroadcastsd (%r8,%r10,8), %ymm3
    
    # Clear ymm2 for dot product
    vxorpd %ymm2, %ymm2, %ymm2
    
    # Vector part (4 at a time)
    xor %r11d, %r11d              # j = 0
    cmp %rax, %r11
    jge .Lscalar_part             # if j >= block size, skip vector
    
.Lvec_loop:
    # Load 4 doubles from A row
    vmovupd (%r9,%r11,8), %ymm4   # A[i][j..j+3]
    
    # Multiply by y_1[j..j+3] and add to ymm2
    vmovupd (%rcx,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    
    # Update x2[j..j+3] += A[i][j..j+3] * y_2[i]
    vmulpd  %ymm3, %ymm4, %ymm5
    vmovupd (%rdx,%r11,8), %ymm6
    vaddpd  %ymm6, %ymm5, %ymm6
    vmovupd %ymm6, (%rdx,%r11,8)
    
    add $4, %r11
    cmp %rax, %r11
    jl .Lvec_loop
    
.Lscalar_part:
    # Reduce ymm2 to scalar sum in xmm0
    vextractf128 $1, %ymm2, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0   # sum in low 64-bit
    vmovq   %xmm0, %xmm1
    # xmm1 now has scalar
    
    # Scalar tail
    cmp %r11, %rdi
    jge .Lscalar_tail_loop_end
    
.Lscalar_tail:
    # load A[i][j] scalar
    mov (%r9,%r11,8), %xmm4
    # sum += A[i][j] * y_1[j]
    movsd (%rcx,%r11,8), %xmm5
    mulsd %xmm4, %xmm5
    addsd %xmm5, %xmm1
    # x2[j] += A[i][j] * y_2[i]
    mulsd %xmm3, %xmm4
    addsd (%rdx,%r11,8), %xmm4
    movsd %xmm4, (%rdx,%r11,8)
    
    inc %r11
    cmp %r11, %rdi
    jg .Lscalar_tail
    
.Lscalar_tail_loop_end:
    # x1[i] += sum
    addsd (%rsi,%r10,8), %xmm1
    movsd %xmm1, (%rsi,%r10,8)
    
    # Advance row pointer by 8*n
    lea (%r9,%rdi,8), %r9
    inc %r10
    jmp .Lrow_loop
    
.Lrow_loop_end:
    vzeroupper
.Ldone:
    ret
    .size mvt, .-mvt
