    .section .rodata
    .align 16
.Lsignmask:
    .quad 0x8000000000000000
    .quad 0x8000000000000000

    .text
    .globl fft
    .type fft, @function
fft:
    # void fft(long n, const double *tw, const double *x, double *y)
    # rdi = n, rsi = tw, rdx = x, rcx = y

    cmp $1, %rdi
    jne .Lgeneral

    # n == 1: w(0) = 1, so y[0] = x[0]
    movsd (%rdx), %xmm0
    movsd 8(%rdx), %xmm1
    movsd %xmm0, (%rcx)
    movsd %xmm1, 8(%rcx)
    ret

.Lgeneral:
    push %rbp
    push %r12
    push %r13
    push %r14
    push %r15

    mov %rdi, %r8          # n
    mov %rsi, %r9          # tw
    mov %rdx, %r10         # x
    mov %rcx, %r11         # y

    mov %r8, %r12
    shr $1, %r12           # half = n/2

    lea -1(%r8), %r13      # mask = n-1  (n is a power of 2)

    xor %r14, %r14          # k = 0
.Lk_loop:
    cmp %r8, %r14
    jge .Ldone

    xorpd %xmm0, %xmm0      # acc_r = 0
    xorpd %xmm1, %xmm1      # acc_i = 0
    xor %r15, %r15          # j = 0

.Lj_loop:
    cmp %r8, %r15
    jge .Lj_done

    mov %r15, %rax
    imul %r14, %rax
    and %r13, %rax           # m = (j*k) mod n  (power-of-two mod via AND)

    cmp %r12, %rax
    jl .Lless_half

    # m >= half: w(m) = -tw[m - half]
    sub %r12, %rax           # mm = m - half
    mov %rax, %rbp
    shl $4, %rbp
    add %r9, %rbp
    movsd (%rbp), %xmm2      # wr (unnegated)
    movsd 8(%rbp), %xmm3     # wi (unnegated)
    xorpd .Lsignmask(%rip), %xmm2
    xorpd .Lsignmask(%rip), %xmm3
    jmp .Lhave_w

.Lless_half:
    # m < half: w(m) = tw[m]
    mov %rax, %rbp
    shl $4, %rbp
    add %r9, %rbp
    movsd (%rbp), %xmm2      # wr
    movsd 8(%rbp), %xmm3     # wi

.Lhave_w:
    mov %r15, %rbp
    shl $4, %rbp
    add %r10, %rbp
    movsd (%rbp), %xmm5      # xr
    movsd 8(%rbp), %xmm6     # xi

    # acc_r += xr*wr - xi*wi
    movsd %xmm5, %xmm7
    mulsd %xmm2, %xmm7       # xmm7 = xr*wr
    movsd %xmm6, %xmm8
    mulsd %xmm3, %xmm8       # xmm8 = xi*wi
    subsd %xmm8, %xmm7       # xmm7 = xr*wr - xi*wi
    addsd %xmm7, %xmm0

    # acc_i += xr*wi + xi*wr
    movsd %xmm5, %xmm7
    mulsd %xmm3, %xmm7       # xmm7 = xr*wi
    movsd %xmm6, %xmm8
    mulsd %xmm2, %xmm8       # xmm8 = xi*wr
    addsd %xmm8, %xmm7       # xmm7 = xr*wi + xi*wr
    addsd %xmm7, %xmm1

    inc %r15
    jmp .Lj_loop

.Lj_done:
    mov %r14, %rbp
    shl $4, %rbp
    add %r11, %rbp
    movsd %xmm0, (%rbp)
    movsd %xmm1, 8(%rbp)

    inc %r14
    jmp .Lk_loop

.Ldone:
    pop %r15
    pop %r14
    pop %r13
    pop %r12
    pop %rbp
    ret

    .size fft, .-fft
