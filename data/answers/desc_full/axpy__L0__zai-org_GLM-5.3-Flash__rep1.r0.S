# axpy: y[i] = a * x[i] + y[i]
# void axpy(long n, double a, const double *x, double *y)
# System V ABI: n in %rdi, a in %xmm0, x in %rsi, y in %rdx

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # If nothing to do, return
    test %rdi, %rdi
    je .Ldone

    # %rdi = n (remaining count), %rsi = x, %rdx = y, %xmm0 = a
    mov %rdi, %rax          # copy of n

.Lvector_loop:
    cmp $4, %rdi
    jl .Lscalar_loop        # fewer than 4 elements left -> scalar tail

    # Load 4 doubles from x and y (safe: non-overlapping, 32-byte step)
    vmovupd (%rsi), %ymm1
    vmulpd (%rcx), %ymm1, %ymm1      # y must be reloaded below; see note
    # (approach: yadd = y[] ; result = a*x + y)

    # Reload is not needed; instead restructure cleanly:
    vmovupd (%rdx), %ymm2
    vmulpd %ymm0, %ymm1, %ymm1       # a * x[i..i+3]
    vaddpd %ymm2, %ymm1, %ymm1       # + y[i..i+3]
    vmovupd %ymm1, (%rdx)

    add $32, %rsi
    add $32, %rdx
    sub $4, %rdi
    jmp .Lvector_loop

.Lscalar_loop:
    # Handle remaining elements one at a time
    test %rdi, %rdi
    je .Ldone

    vmulsd (%rsi), %xmm0, %xmm1      # a * x[i]
    vaddsd (%rdx), %xmm1, %xmm1      # + y[i]
    vmovsd %xmm1, (%rdx)

    add $8, %rsi
    add $8, %rdx
    sub $1, %rdi
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    ret

    .size axpy, .-axpy
