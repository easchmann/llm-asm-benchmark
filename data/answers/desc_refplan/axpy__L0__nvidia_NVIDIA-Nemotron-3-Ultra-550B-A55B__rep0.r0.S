.section .text
.globl axpy
.type axpy, @function
axpy:
    # Arguments:
    #   rdi = n (long)
    #   xmm0 = a (double)
    #   rsi = x (const double *)
    #   rdx = y (double *)

    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4 (end index for vector loop)
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a] (AVX2 broadcast)
    xor     %rcx, %rcx            # rcx = i = 0

.Lvector_loop:
    cmp     %rax, %rcx
    jge     .Lscalar_loop

    vmovupd (%rsi, %rcx, 8), %ymm1        # load x[i..i+3] (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1           # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1 # ymm1 += y[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)        # store y[i..i+3] (unaligned)

    add     $4, %rcx
    jmp     .Lvector_loop

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone

    vmovsd  (%rsi, %rcx, 8), %xmm1        # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1           # xmm1 = a * x[i]
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)        # store y[i]

    inc     %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret

.size axpy, .-axpy
