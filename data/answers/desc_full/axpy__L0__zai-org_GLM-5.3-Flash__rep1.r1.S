# axpy: y[i] = a * x[i] + y[i]
# void axpy(long n, double a, const double *x, double *y)
# System V ABI: n in %rdi, a in %xmm0, x in %rsi, y in %rdx

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Save arguments in callee-saved registers so we don't depend on
    # incoming register values beyond the documented ones.
    push %rbx
    push %rbp
    push %r12            # aligns stack to 16 bytes (3 pushes)

    mov %rdi, %rbp       # %rbp = n (remaining count)
    mov %rsi, %rbx       # %rbx = x pointer
    mov %rdx, %r12       # %r12 = y pointer
    # %xmm0 = a (kept as is;.broadcast already done since it's the full value)

.Lvector_loop:
    cmp $4, %rbp
    jl .Lscalar_loop     # fewer than 4 elements left -> scalar tail

    # Process 4 doubles with AVX
    vmovupd (%rbx), %ymm1          # x[i..i+3]
    vmovupd (%r12), %ymm2          # y[i..i+3]
    vmulpd %ymm0, %ymm1, %ymm1     # a * x[i..i+3]
    vaddpd %ymm2, %ymm1, %ymm1     # + y[i..i+3]
    vmovupd %ymm1, (%r12)          # store result

    add $32, %rbx
    add $32, %r12
    sub $4, %rbp
    jmp .Lvector_loop

.Lscalar_loop:
    test %rbp, %rbp
    je .Ldone

    vmovsd (%rbx), %xmm1           # x[i]
    vmulsd %xmm0, %xmm1, %xmm1     # a * x[i]
    vaddsd (%r12), %xmm1, %xmm1    # + y[i]
    vmovsd %xmm1, (%r12)           # store result

    add $8, %rbx
    add $8, %r12
    sub $1, %rbp
    jmp .Lscalar_loop

.Ldone:
    vzeroupper
    pop %r12
    pop %rbp
    pop %rbx
    ret

    .size axpy, .-axpy
