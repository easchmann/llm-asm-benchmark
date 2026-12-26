.text
.globl axpy
.type axpy, @function

// void axpy(long n, double a, const double *x, double *y)
// SysV AMD64 ABI:
//   n -> %rdi
//   a -> %xmm0
//   x -> %rsi
//   y -> %rdx

axpy:
    // Broadcast scalar 'a' to all elements of a vector register.
    // vbroadcastsd can source from memory or a GPR-uploaded XMM, but
    // simplest here: shufpd / vpermilpd to duplicate xmm0's low element.
    vbroadcastsd %xmm0, %ymm0       // ymm0 = [a, a, a, a]

    // Vector loop runs while n >= 4, taking 4 doubles per iteration.
    // Guard the main loop against small n.
    cmpq $4, %rdi
    jl .Lremainder

    // Compute the number of 4-element steps: n4 = n / 4  -> counter in %rax.
    movq %rdi, %rax
    shrq $2, %rax                // rax = n >> 2 (number of 4-wide blocks)

.Lloop4:
    vmovupd (%rsi), %ymm1        // ymm1 = x[i .. i+3]
    vmovupd (%rdx), %ymm2        // ymm2 = y[i .. i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2   // ymm2 += ymm1 * ymm0  => a*x + y
    vmovupd %ymm2, (%rdx)        // store back into y

    addq $32, %rsi               // advance x by 4 doubles
    addq $32, %rdx               // advance y by 4 doubles
    decq %rax
    jnz .Lloop4

.Lremainder:
    // Tail: process remaining elements, 2 at a time first, then 1.
    // Recompute remaining n: tail = n % 4. Since we consumed n/4 blocks,
    // we can figure out tail length by testing low 2 bits of n.
    movq %rdi, %rax
    andq $3, %rax                // tail count in rax (0..3)

    // Process 2 elements if tail >= 2
    cmpq $2, %rax
    jb .Lsingle

    vmovupd (%rsi), %xmm1        // x tail[0..1]
    vmovupd (%rdx), %xmm2        // y tail[0..1]
    vbroadcastsd %xmm0, %xmm0    // duplicate 'a' into xmm; keeps low 2 dups
    // Alternatively use the already-broadcast lower half of ymm0:
    // vextractf128 is unnecessary; vpermilpd on ymm0's low half would
    // duplicate. Simplest: a was already broadcast; use vshufpd on xmm0.
    vshufpd $0, %xmm0, %xmm0, %xmm0   // xmm0 = [a, a]
    vfmadd231pd %xmm1, %xmm0, %xmm2
    vmovupd %xmm2, (%rdx)

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rax                // consumed 2 tail elements

.Lsingle:
    testq %rax, %rax
    jz .Ldone

    vmovsd (%rsi), %xmm1
    vmovsd (%rdx), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2   // a in low lane of ymm0 is still 'a'
    vmovsd %xmm2, (%rdx)

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
