.section .text
.globl axpy
.type axpy, @function
axpy:
    # System V AMD64 calling convention:
    # rdi = n (long)
    # xmm0 = a (double)
    # rsi = x (const double*)
    # rdx = y (double*)

    mov    %rdi, %rax            # copy n
    and    $-4, %rax             # round down to multiple of 4 (end of vector loop)
    vbroadcastsd %xmm0, %ymm0    # broadcast scalar a to all 4 lanes of ymm0
    xor    %rcx, %rcx            # i = 0

.Lvec_loop:
    cmp    %rax, %rcx
    jge    .Lscalar_loop         # if i >= n_vec_end, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1      # load x[i..i+3] (unaligned)
    vmulpd  %ymm0, %ymm1, %ymm1         # ymm1 = a * x[i..i+3]
    vaddpd  (%rdx, %rcx, 8), %ymm1, %ymm1 # ymm1 += y[i..i+3] (load + add)
    vmovupd %ymm1, (%rdx, %rcx, 8)      # store y[i..i+3] (unaligned)

    add    $4, %rcx
    jmp    .Lvec_loop

.Lscalar_loop:
    cmp    %rdi, %rcx
    jge    .Lend                 # if i >= n, finish

    vmovsd  (%rsi, %rcx, 8), %xmm1       # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1          # xmm1 = a * x[i] (low lane of xmm0 is a)
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)       # store y[i]

    add    $1, %rcx
    jmp    .Lscalar_loop

.Lend:
    vzeroupper
    ret

.size axpy, .-axpy
