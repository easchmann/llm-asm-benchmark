    .section .rodata
    .align 32
.Lc0125:
    .quad 0x3fb0000000000000
    .quad 0x3fb0000000000000
    .quad 0x3fb0000000000000
    .quad 0x3fb0000000000000
.Lc025:
    .quad 0x3fc0000000000000
    .quad 0x3fc0000000000000
    .quad 0x3fc0000000000000
    .quad 0x3fc0000000000000

    .text
    .globl heat3d
    .type heat3d, @function
heat3d:
    push rbp
    push rbx
    push r12
    push r13
    push r14
    push r15
    push r12

    mov r12, rsi              # r12 = n
    mov rax, rsi
    mul rsi                   # rdx:rax = n*n
    mov r13, rax              # r13 = n*n
    mov r14, rdi              # r14 = tsteps
    mov r15, rdx              # r15 = A
    mov rbx, rcx              # rbx = B
    lea r8, [rsi, rsi*7]     # r8 = n*8
    lea r9, [r13, r13*7]     # r9 = n*n*8
    mov r10, r12
    sub r10, $2              # r10 = n-2

    vmovapd .Lc0125(%rip), %ymm0
    vmovapd .Lc025(%rip), %ymm1

.Ltstep:
    # ===== Pass 1: B[i][j][k] = f(A) =====
    mov rax, r10
.Li_p1:
    mov rcx, r10
.Lj_p1:
    mov r11, rax
    imul r11, r9
    mov rdx, rcx
    imul rdx, r8
    add r11, rdx
    lea rdi, [r15 + r11 + 8]
    lea rsi, [rbx + r11 + 8]
    mov rdx, r10
    shr rdx, $2
    mov r11d, r10d
    and r11d, $3
    test rdx, rdx
    jz .Lscal_p1
.Lvec_p1:
    vmovupd 0(%rdi), %ymm2
    vmovupd -8(%rdi), %ymm3
    vmovupd 8(%rdi), %ymm4
    vmovupd -%r9(%rdi), %ymm5
    vmovupd %r9(%rdi), %ymm6
    vmovupd -%r8(%rdi), %ymm7
    vmovupd %r8(%rdi), %ymm8
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm6, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm8, %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rsi)
    addq $32, %rdi
    addq $32, %rsi
    dec rdx
    jnz .Lvec_p1
.Lscal_p1:
    test r11d, r11d
    jz .Ljdone_p1
.Lscal_loop_p1:
    movsd 0(%rdi), %xmm2
    movsd -8(%rdi), %xmm3
    movsd 8(%rdi), %xmm4
    movsd -%r9(%rdi), %xmm5
    movsd %r9(%rdi), %xmm6
    movsd -%r8(%rdi), %xmm7
    movsd %r8(%rdi), %xmm8
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    addsd %xmm6, %xmm3
    addsd %xmm7, %xmm3
    addsd %xmm8, %xmm3
    mulsd .Lc0125(%rip), %xmm3
    mulsd .Lc025(%rip), %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, 0(%rsi)
    addq $8, %rdi
    addq $8, %rsi
    dec r11
    jnz .Lscal_loop_p1
.Ljdone_p1:
    dec rcx
    jnz .Lj_p1
    dec rax
    jnz .Li_p1

    # ===== Pass 2: A[i][j][k] = f(B) =====
    mov rax, r10
.Li_p2:
    mov rcx, r10
.Lj_p2:
    mov r11, rax
    imul r11, r9
    mov rdx, rcx
    imul rdx, r8
    add r11, rdx
    lea rdi, [rbx + r11 + 8]
    lea rsi, [r15 + r11 + 8]
    mov rdx, r10
    shr rdx, $2
    mov r11d, r10d
    and r11d, $3
    test rdx, rdx
    jz .Lscal_p2
.Lvec_p2:
    vmovupd 0(%rdi), %ymm2
    vmovupd -8(%rdi), %ymm3
    vmovupd 8(%rdi), %ymm4
    vmovupd -%r9(%rdi), %ymm5
    vmovupd %r9(%rdi), %ymm6
    vmovupd -%r8(%rdi), %ymm7
    vmovupd %r8(%rdi), %ymm8
    vaddpd %ymm4, %ymm3, %ymm3
    vaddpd %ymm5, %ymm3, %ymm3
    vaddpd %ymm6, %ymm3, %ymm3
    vaddpd %ymm7, %ymm3, %ymm3
    vaddpd %ymm8, %ymm3, %ymm3
    vmulpd %ymm0, %ymm3, %ymm3
    vmulpd %ymm1, %ymm2, %ymm2
    vaddpd %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, 0(%rsi)
    addq $32, %rdi
    addq $32, %rsi
    dec rdx
    jnz .Lvec_p2
.Lscal_p2:
    test r11d, r11d
    jz .Ljdone_p2
.Lscal_loop_p2:
    movsd 0(%rdi), %xmm2
    movsd -8(%rdi), %xmm3
    movsd 8(%rdi), %xmm4
    movsd -%r9(%rdi), %xmm5
    movsd %r9(%rdi), %xmm6
    movsd -%r8(%rdi), %xmm7
    movsd %r8(%rdi), %xmm8
    addsd %xmm4, %xmm3
    addsd %xmm5, %xmm3
    addsd %xmm6, %xmm3
    addsd %xmm7, %xmm3
    addsd %xmm8, %xmm3
    mulsd .Lc0125(%rip), %xmm3
    mulsd .Lc025(%rip), %xmm2
    addsd %xmm3, %xmm2
    movsd %xmm2, 0(%rsi)
    addq $8, %rdi
    addq $8, %rsi
    dec r11
    jnz .Lscal_loop_p2
.Ljdone_p2:
    dec rcx
    jnz .Lj_p2
    dec rax
    jnz .Li_p2

    dec r14
    jnz .Ltstep

    vzeroupper
    pop r12
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbx
    pop rbp
    ret
    .size heat3d, .-heat3d
