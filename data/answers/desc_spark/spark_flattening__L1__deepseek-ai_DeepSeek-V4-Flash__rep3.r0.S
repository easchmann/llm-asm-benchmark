/*
   void spark_flattening(long n, const double *q, double *flat)
   Computes the flattening parameter for each cell.
*/

    .text
    .globl spark_flattening
    .type spark_flattening, @function

spark_flattening:
    // rdi = n
    // rsi = q
    // rdx = flat

    // Save callee-saved registers we will use
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    // n in rdi, but we need it as 64-bit later.
    movq %rdi, %r15          // r15 = n
    movq %rsi, %r12          // r12 = q base pointer
    movq %rdx, %r13          // r13 = flat base pointer

    // Constants
    movsd .LC0(%rip), %xmm14   // 1e-99
    movsd .LC1(%rip), %xmm13   // 0.85
    movsd .LC2(%rip), %xmm12   // 0.75
    movsd .LC3(%rip), %xmm11   // 0.25
    movsd .LC4(%rip), %xmm10   // 1.0
    movsd .LC5(%rip), %xmm8    // 0.85 - 0.75 = 0.1
    movsd .LC6(%rip), %xmm9    // 0.75 - 0.25 = 0.5

    // loop over i = 0 .. n-1
    xorl %ebx, %ebx            // i = 0
    movq $1, %rax              // dummy for alignment

.Lloop_i:
    cmpq %r15, %rbx
    jge .Ldone

    // At start: flat[i] = 1.0
    movsd %xmm10, %xmm15       // m = 1.0

    // Loop over neighbor j = i-1, i, i+1
    // We'll handle each separately with indexing relative to i.

    // ------------------------------------------
    // j = i-1
    // Offset q for cell (i-1): 7*( (i-1)+3 ) = 7*(i+2)
    // We need q[ (i-1)+3 +v ] = q[ i+2 +v ] for v=0..6
    // Actually q layout: cell k at q[7*(k+3)+v]

    // Precompute some values used for all j's.
    // For each j we need:
    //   p[j]  = q[7*(j+3)+4]
    //   p[j-1]= q[7*(j+2)+4]
    //   p[j+1]= q[7*(j+4)+4]
    //   p[j-2]= q[7*(j+1)+4]
    //   p[j+2]= q[7*(j+5)+4]
    //   u[j-1], u[j+1]  v=1
    //   gamma[j]         v=5

    // Helper: base address of cell k: r = r12 + 8*(7*(k+3))
    // For k = j-1:
    //   base = r12 + 8*7*(j+2) = r12 + 56*(j+2)

    // compute index mul
    movq %rbx, %rcx              // rcx = i
    subq $2, %rcx                // rcx = i-2   for j=i-1 -> base offset=(i-2)+? wait
    // Actually for j=i-1: k=j-1=i-2, k+1=i-1, k+2=i, k-1=i-3, k-2=i-4
    // Let's use helper macro-like via registers.

    // We'll do for each j:
    // Set r8 = j index (i-1, i, i+1)
    // Compute:
    //   a = p[j+1] - p[j-1]
    //   b = p[j+2] - p[j-2]
    //   d1 = fabs(a), d2 = fabs(b)
    //   beta = d1 / max(d2, 1e-99)
    //   z = d1 / (gamma[j] * p[j])
    //   f = max(0, min(1, (0.85 - beta)/(0.1)))
    //   if u[j+1] < u[j-1]:
    //       f = max(f, min(1, (0.75 - z)/0.5))
    //   else:
    //       f = 1.0
    //   m = min(m, f)

    // Since we have only 3 neighbor iterations, we will unroll them.

    // ---- j = i-1 ----
    // r8 = i-1
    movq %rbx, %r8
    subq $1, %r8

    // compute addresses
    // For a given j, we need:
    //   j-2, j-1, j, j+1, j+2
    // We'll compute offsets:
    //   base_for_j = 56*(j+3)
    // Then for v=4: q[base+4*8]
    // Compute addresses for value index 4 (pressure)
    leaq (%r12,%r8,8), %rax       // rax = r12 + 8*j   [wrong factor, need 7 doubles per cell]
    // Actually we need 8*(7*(j+3)+v) = 56*(j+3)+8v
    // Compute 56*(j+3) = 56*j+168
    imulq $56, %r8, %rcx
    addq $168, %rcx               // rcx = 56*j+168 = 7*8*(j+3)

    // Addresses for each needed value:
    // p[j-2] = q + rcx + 8*4 - 56*2? Wait: j-2 -> offset = 56*((j-2)+3)=56*j+56 = rcx-112
    // p[j-1] = + 8*4 + (rcx-56)
    // p[j]   = + 8*4 + rcx
    // p[j+1] = + 8*4 + (rcx+56)
    // p[j+2] = + 8*4 + (rcx+112)

    // u[j-1] = + 8*1 + (rcx-56)
    // u[j+1] = + 8*1 + (rcx+56)
    // gamma[j] = + 8*5 + rcx

    // Load values
    movq %r12, %rax
    addq %rcx, %rax
    // p[j-2]
    movsd -112(%rax), %xmm0       // p[j-2]
    // p[j+2]
    movsd 112(%rax), %xmm1        // p[j+2]
    // d2 = |p[j+2] - p[j-2]|
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1       // abs

    // p[j-1]
    movsd -56(%rax), %xmm0
    // p[j+1]
    movsd 56(%rax), %xmm2
    // d1 = |p[j+1] - p[j-1]|
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    // beta = d1 / max(d2, 1e-99)
    maxsd %xmm14, %xmm1           // compute max(d2, tiny)
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0            // beta

    // z = d1 / (gamma[j] * p[j])
    // Load gamma[j] (v=5)
    movsd 40(%rax), %xmm3         // gamma
    // Load p[j] (v=4)
    movsd 32(%rax), %xmm4         // p[j]
    mulsd %xmm4, %xmm3            // gamma * p
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5            // z

    // f = max(0, min(1, (0.85 - beta)/0.1))
    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6            // 0.85 - beta
    divsd %xmm8, %xmm6            // /0.1
    // clamp to [0,1]
    maxsd %xmm14, %xmm6           // max with 0, but tiny is fine for 0
    movsd %xmm10, %xmm7
    minsd %xmm7, %xmm6            // min with 1

    // Check u[j+1] < u[j-1]
    movsd -48(%rax), %xmm0        // u[j-1] (v=1, offset -56+8= -48)
    movsd 64(%rax), %xmm1         // u[j+1] (v=1, offset 56+8=64)
    comisd %xmm0, %xmm1
    jb  .Luj1_less                // if u[j+1] < u[j-1]
    // else set f=1.0
    movsd %xmm10, %xmm6
    jmp .Lapply_j1

.Luj1_less:
    // f = max(f, min(1, (0.75 - z)/0.5))
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0            // 0.75 - z
    divsd %xmm9, %xmm0            // /0.5
    // clamp
    maxsd %xmm14, %xmm0
    minsd %xmm7, %xmm0
    maxsd %xmm6, %xmm0            // max(f_orig, this)
    movsd %xmm0, %xmm6

.Lapply_j1:
    // m = min(m, f)
    minsd %xmm6, %xmm15

    // ---- j = i ----
    movq %rbx, %r8
    // compute rcx = 56*i+168
    imulq $56, %r8, %rcx
    addq $168, %rcx
    movq %r12, %rax
    addq %rcx, %rax

    movsd -112(%rax), %xmm0
    movsd 112(%rax), %xmm1
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1

    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm2
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0

    movsd 40(%rax), %xmm3
    movsd 32(%rax), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm14, %xmm6
    movsd %xmm10, %xmm7
    minsd %xmm7, %xmm6

    movsd -48(%rax), %xmm0
    movsd 64(%rax), %xmm1
    comisd %xmm0, %xmm1
    jb  .Luj2_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j2

.Luj2_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm14, %xmm0
    minsd %xmm7, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j2:
    minsd %xmm6, %xmm15

    // ---- j = i+1 ----
    movq %rbx, %r8
    addq $1, %r8
    imulq $56, %r8, %rcx
    addq $168, %rcx
    movq %r12, %rax
    addq %rcx, %rax

    movsd -112(%rax), %xmm0
    movsd 112(%rax), %xmm1
    subsd %xmm0, %xmm1
    andpd .LC7(%rip), %xmm1

    movsd -56(%rax), %xmm0
    movsd 56(%rax), %xmm2
    subsd %xmm0, %xmm2
    andpd .LC7(%rip), %xmm2

    maxsd %xmm14, %xmm1
    movsd %xmm2, %xmm0
    divsd %xmm1, %xmm0

    movsd 40(%rax), %xmm3
    movsd 32(%rax), %xmm4
    mulsd %xmm4, %xmm3
    movsd %xmm2, %xmm5
    divsd %xmm3, %xmm5

    movsd %xmm13, %xmm6
    subsd %xmm0, %xmm6
    divsd %xmm8, %xmm6
    maxsd %xmm14, %xmm6
    movsd %xmm10, %xmm7
    minsd %xmm7, %xmm6

    movsd -48(%rax), %xmm0
    movsd 64(%rax), %xmm1
    comisd %xmm0, %xmm1
    jb  .Luj3_less
    movsd %xmm10, %xmm6
    jmp .Lapply_j3

.Luj3_less:
    movsd %xmm12, %xmm0
    subsd %xmm5, %xmm0
    divsd %xmm9, %xmm0
    maxsd %xmm14, %xmm0
    minsd %xmm7, %xmm0
    maxsd %xmm6, %xmm0
    movsd %xmm0, %xmm6

.Lapply_j3:
    minsd %xmm6, %xmm15

    // flat[i] = m
    movsd %xmm15, (%r13,%rbx,8)

    // increment i
    incq %rbx
    jmp .Lloop_i

.Ldone:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

    .section .rodata
.LC0: .double 1e-99
.LC1: .double 0.85
.LC2: .double 0.75
.LC3: .double 0.25
.LC4: .double 1.0
.LC5: .double 0.1
.LC6: .double 0.5
.LC7: .quad 0x7FFFFFFFFFFFFFFF   // abs mask for double

    .size spark_flattening, .-spark_flattening
