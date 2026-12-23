.section .text
.p2align 4
.globl axpy
.type axpy, @function

axpy:
    # rdi = n, xmm0 = a, rsi = x, rdx = y
    # rax = n rounded down to multiple of 4 (end of vector loop)
    # rcx = element index i
    # ymm0 = broadcast(a)
    # ymm1 = temporary vector register
    # xmm1 = temporary scalar register (low lane of ymm1)

    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4  (multiple of 4)
    xor     %rcx, %rcx            # i = 0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lscalar_loop         # if i >= n_vec_end, go to scalar cleanup

    vmovupd (%rsi,%rcx,8), %ymm1          # load 4 doubles from x[i]
    vmulpd  %ymm0, %ymm1, %ymm1           # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx,%rcx,8), %ymm1, %ymm1   # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx,%rcx,8)          # store 4 doubles to y[i]

    add     $4, %rcx
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone              # if i >= n, finish

    vmovsd  (%rsi,%rcx,8), %xmm1        # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1         # xmm1 = a * x[i]  (low lane of ymm0 is a)
    vaddsd  (%rdx,%rcx,8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx,%rcx,8)        # store y[i]

    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
