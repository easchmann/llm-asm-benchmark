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
    // Broadcast scalar 'a' into all 4 lanes of ymm0.
    vbroadcastsd %xmm0, %ymm0         // ymm0 = [a, a, a, a]

    // Vector loop handles 4 doubles per iteration while n >= 4.
    cmpq $4, %rdi
    jl .Lremainder

    movq %rdi, %rax
    shrq $2, %rax                       // rax = n >> 2 (number of 4-wide blocks)

.Lloop4:
    vmovupd (%rsi), %ymm1               // ymm1 = x[i..i+3]
    vmovupd (%rdx), %ymm2               // ymm2 = y[i..i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2     // ymm2 += ymm1 * ymm0
    vmovupd %ymm2, (%rdx)               // y[i..i+3] = a*x[i..i+3] + y[i..i+3]

    addq $32, %rsi
    addq $32, %rdx
    decq %rax
    jnz .Lloop4

.Lremainder:
    // tail = n % 4 in %rax.
    movq %rdi, %rax
    andq $3, %rax

    // Process 2 elements if tail >= 2.
    cmpq $2, %rax
    jb .Lsingle

    vmovupd (%rsi), %xmm1               // x tail[0..1]
    vmovupd (%rdx), %xmm2               // y tail[0..1]
    vshufpd $0, %xmm0, %xmm0, %xmm0     // xmm0 = [a, a]  (safe since a is scalar)
    vfmadd231pd %xmm1, %xmm0, %xmm2
    vmovupd %xmm2, (%rdx)

    addq $16, %rsi
    addq $16, %rdx
    subq $2, %rax

    // If tail == 3 originally, one element remains; else done.
    testq %rax, %rax
    jz .Ldone

.Lsingle:
    vmovsd (%rsi), %xmm1                // x tail[last]
    vmovsd (%rdx), %xmm2                // y tail[last]
    vfmadd231sd %xmm1, %xmm0, %xmm2     // y += a*x
    vmovsd %xmm2, (%rdx)

.Ldone:
    vzeroupper
    ret
.size axpy, .-axpy
