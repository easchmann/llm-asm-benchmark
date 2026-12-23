# axpy: y[i] = a * x[i] + y[i]
# void axpy(long n, double a, const double *x, double *y)
# System V ABI: n in %rdi, a in %xmm0 (scalar, low 64 bits), x in %rsi, y in %rdx

    .text
    .globl axpy
    .type axpy, @function
axpy:
    # Save arguments in callee-saved registers.
    push %rbx
    push %rbp
    push %r12            # 3 pushes -> stack now 16-byte aligned (after ret addr)

    mov %rdi, %rbp       # %rbp = n (remaining count)
    mov %rsi, %rbx       # %rbx = x pointer
    mov %rdx, %r12       # %r12 = y pointer

    # CRITICAL FIX: broadcast the scalar 'a' (in low 64 bits of %xmm0)
    # to all 4 lanes of a ymm register. The upper 192 bits of the incoming
    # %xmm0 are NOT guaranteed to hold 'a' (they may be garbage), so using
    # the raw %ymm0 for vmulpd was reading undefined bits.
    vbroadcastsd %xmm0, %ymm0        # %ymm0 = [a, a, a, a] (AVX2 form)

.Lvector_loop:
    cmp $4, %rbp
    jl .Lscalar_loop     # fewer than 4 elements left -> scalar tail

    # Process 4 doubles with AVX (unaligned access handles any alignment)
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
