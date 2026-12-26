.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    mov     %rdi, %rax            # rax = n
    and     $-4, %rax             # rax = n & -4 (end of vector loop)
    xor     %rcx, %rcx            # rcx = i = 0
    vbroadcastsd %xmm0, %ymm0     # ymm0 = [a, a, a, a]

.Lvec_loop:
    cmp     %rax, %rcx
    jge     .Lscalar_loop         # if i >= n_vec, goto scalar loop

    vmovupd (%rsi, %rcx, 8), %ymm1   # load x[i..i+3]
    vmulpd  %ymm0, %ymm1, %ymm1      # ymm1 = a * x
    vmovupd (%rdx, %rcx, 8), %ymm2   # load y[i..i+3]
    vaddpd  %ymm2, %ymm1, %ymm1      # ymm1 = a*x + y
    vmovupd %ymm1, (%rdx, %rcx, 8)   # store y[i..i+3]

    add     $4, %rcx
    jmp     .Lvec_loop

.Lscalar_loop:
    cmp     %rdi, %rcx
    jge     .Ldone                # if i >= n, done

    vmovsd  (%rsi, %rcx, 8), %xmm1    # load x[i]
    vmulsd  %xmm0, %xmm1, %xmm1       # xmm1 = a * x[i]
    vaddsd  (%rdx, %rcx, 8), %xmm1, %xmm1 # xmm1 += y[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)    # store y[i]

    add     $1, %rcx
    jmp     .Lscalar_loop

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
