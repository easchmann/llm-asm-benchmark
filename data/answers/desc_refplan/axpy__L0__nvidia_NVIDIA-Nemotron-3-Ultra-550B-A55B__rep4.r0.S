.text
.globl axpy
.type axpy, @function
axpy:
    # rdi = n, rsi = x, rdx = y, xmm0 = a
    mov     rax, rdi                # rax = n
    and     rax, -4                 # rax = n rounded down to multiple of 4 (vector loop limit)
    vbroadcastsd ymm0, xmm0         # ymm0 = [a, a, a, a] (xmm0 still holds a for scalar part)
    xor     rcx, rcx                # rcx = i = 0

.Lvector_loop:
    cmp     rcx, rax
    jge     .Lscalar_loop           # if i >= vector_limit, exit vector loop

    vmovupd (%rsi, %rcx, 8), %ymm1  # load 4 doubles from x[i]
    vmulpd  %ymm0, %ymm1, %ymm1     # ymm1 = a * x[i..i+3]
    vmovupd (%rdx, %rcx, 8), %ymm2  # load 4 doubles from y[i]
    vaddpd  %ymm2, %ymm1, %ymm1     # ymm1 = y[i..i+3] + a*x[i..i+3]
    vmovupd %ymm1, (%rdx, %rcx, 8)  # store 4 doubles to y[i]

    add     $4, rcx                 # i += 4
    jmp     .Lvector_loop

.Lscalar_loop:
    cmp     rcx, rdi
    jge     .Lend                   # if i >= n, done

    vmovsd  (%rsi, %rcx, 8), %xmm1  # load x[i]
    mulsd   %xmm0, %xmm1            # xmm1 = a * x[i]
    vmovsd  (%rdx, %rcx, 8), %xmm2  # load y[i]
    addsd   %xmm2, %xmm1            # xmm1 = y[i] + a*x[i]
    vmovsd  %xmm1, (%rdx, %rcx, 8)  # store y[i]

    inc     rcx                     # i += 1
    jmp     .Lscalar_loop

.Lend:
    vzeroupper                      # avoid AVX-SSE transition penalty
    ret
.size axpy, .-axpy
