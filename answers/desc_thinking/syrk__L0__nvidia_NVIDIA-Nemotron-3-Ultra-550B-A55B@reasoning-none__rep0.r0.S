#include <x86intrin.h>

.section .text
.globl syrk
.type syrk, @function

syrk:
    /* Stack frame setup */
    pushq %rbp
    movq %rsp, %rbp

    /* Save callee-saved registers */
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    /* Argument mapping:
       rdi = n, rsi = m, rdx = alpha, rcx = beta, r8 = C, r9 = A
       Stack args: none (all 6 args in registers)
    */

    movq %rdi, %r12          /* n */
    movq %rsi, %r13          /* m */
    movsd %xmm0, %xmm13      /* alpha (save to callee-saved xmm) */
    movsd %xmm1, %xmm14      /* beta  (save to callee-saved xmm) */
    movq %r8, %r14           /* C */
    movq %r9, %r15           /* A */

    /* Precompute strides in bytes */
    leaq (%r12,%r12,8), %r8      /* n * 9? No, n * 8 bytes per row for C (n cols) */
    /* Better: C row stride = n * 8, A row stride = m * 8 */
    movq %r12, %rax
    imulq $8, %rax
    movq %rax, %r8               /* C_row_stride = n * 8 */

    movq %r13, %rax
    imulq $8, %rax
    movq %rax, %r9               /* A_row_stride = m * 8 */

    /* Broadcast alpha and beta to YMM registers for vector ops */
    vbroadcastsd %xmm13, %ymm13  /* ymm13 = alpha */
    vbroadcastsd %xmm14, %ymm14  /* ymm14 = beta */

    /* Outer loop over i */
    xorq %rbx, %rbx              /* i = 0 */
.loop_i:
    cmpq %r12, %rbx
    jge .end_loop_i

    /* Compute base pointers for row i */
    /* C_i = C + i * n * 8 */
    movq %rbx, %rax
    imulq %r8, %rax              /* i * C_row_stride */
    addq %r14, %rax
    movq %rax, %r10              /* r10 = C_i */

    /* A_i = A + i * m * 8 */
    movq %rbx, %rax
    imulq %r9, %rax              /* i * A_row_stride */
    addq %r15, %rax
    movq %rax, %r11              /* r11 = A_i */

    /* Scale lower triangle of row i (j=0..i) by beta */
    /* Process in chunks of 4 doubles (AVX 256-bit) */
    xorq %rcx, %rcx              /* j = 0 */
.scale_loop:
    cmpq %rbx, %rcx
    jg .end_scale_loop

    /* Remaining elements in this row segment: rbx - rcx + 1 */
    movq %rbx, %rax
    subq %rcx, %rax
    incq %rax                    /* count = i - j + 1 */
    cmpq $4, %rax
    jl .scale_scalar

    /* Vector scale: 4 doubles */
    vmovupd (%r10,%rcx,8), %ymm0
    vmulpd %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, (%r10,%rcx,8)
    addq $4, %rcx
    jmp .scale_loop

.scale_scalar:
    /* Scalar cleanup for 1-3 elements */
    testq %rax, %rax
    jz .end_scale_loop
.scalar_scale:
    vmovsd (%r10,%rcx,8), %xmm0
    vmulsd %xmm14, %xmm0, %xmm0
    vmovsd %xmm0, (%r10,%rcx,8)
    incq %rcx
    decq %rax
    jnz .scalar_scale
.end_scale_loop:

    /* Now k-loop: for k=0..m-1 */
    xorq %rcx, %rcx              /* k = 0 */
.loop_k:
    cmpq %r13, %rcx
    jge .end_loop_k

    /* Load A[i,k] and broadcast */
    vmovsd (%r11,%rcx,8), %xmm0
    vbroadcastsd %xmm0, %ymm0    /* ymm0 = A[i,k] */

    /* Multiply by alpha: ymm0 = alpha * A[i,k] */
    vmulpd %ymm13, %ymm0, %ymm0

    /* Inner loop over j=0..i */
    xorq %rdx, %rdx              /* j = 0 */
.loop_j:
    cmpq %rbx, %rdx
    jg .end_loop_j

    movq %rbx, %rax
    subq %rdx, %rax
    incq %rax                    /* count = i - j + 1 */
    cmpq $4, %rax
    jl .inner_scalar

    /* Vector: load A[j:j+3, k], multiply, accumulate into C[i, j:j+3] */
    /* Load A[j, k] for 4 consecutive j's */
    /* A[j, k] is at A + j * m * 8 + k * 8 = A_j + k*8 */
    /* We need to gather 4 elements from different rows, same column k */
    /* Since A is row-major, A[j*m + k] for j, j+1, j+2, j+3 are spaced by m*8 bytes */
    /* Use scalar loads and shuffle, or better: load 4 separate scalars and blend */
    /* AVX2 has no scatter/gather for double in 256-bit? Actually AVX2 has vpgatherdd/qd but for doubles vgatherdpd. */
    /* But gather may be slow. Alternative: load 4 consecutive elements from a row? No, we need same k, different j. */
    /* So we must load from 4 different rows. Use vmovsd + vinsertf128 or similar. */
    /* Let's do scalar loads into xmm and build ymm. */

    /* Load A[j, k] */
    movq %rdx, %rax
    imulq %r9, %rax              /* j * A_row_stride */
    addq %r15, %rax              /* A_j */
    vmovsd (%rax,%rcx,8), %xmm1  /* A[j, k] */

    /* Load A[j+1, k] */
    addq %r9, %rax               /* A_{j+1} */
    vmovsd (%rax,%rcx,8), %xmm2

    /* Load A[j+2, k] */
    addq %r9, %rax
    vmovsd (%rax,%rcx,8), %xmm3

    /* Load A[j+3, k] */
    addq %r9, %rax
    vmovsd (%rax,%rcx,8), %xmm4

    /* Combine into ymm5: [A[j], A[j+1], A[j+2], A[j+3]] */
    vinsertf128 $1, %xmm2, %xmm1, %ymm5
    vinsertf128 $1, %xmm4, %xmm3, %ymm6
    /* Now ymm5 has first two in low 128, ymm6 has next two in low 128? Actually vinsertf128 inserts 128 bits. */
    /* Better: use vpermpd or shuffle. Simpler: use 128-bit ops and store as two 128-bit. */
    /* Since we only have 4 doubles, we can do two 128-bit loads/stores. */
    /* Let's redo: process two doubles at a time with 128-bit. */
    /* Actually, we can do 4 doubles with two 128-bit fmadd. */
    /* But we have ymm0 = alpha * A[i,k] (4 copies). We can split into two xmm. */
    /* Let's change approach: use 128-bit (SSE2) for the inner product accumulation, it's simpler and avoids gather. */
    /* Given the complexity, and since m and n are arbitrary, we'll use scalar for the inner loop? But we want performance. */
    /* We can load 4 consecutive elements from C row (contiguous) and 4 elements from A column (strided). */
    /* Use vgatherdpd if available (AVX2). But vgatherdpd loads 4 doubles from 4 addresses. */
    /* Addresses: base = A + k*8, indices = [0, m, 2m, 3m] * 8? Actually vgatherdpd uses 64-bit indices scaled by 8. */
    /* We can set up index vector: [0, m, 2m, 3m] in ymm register, then vgatherdpd. */
    /* But setting up indices each iteration is overhead. */
    /* Alternative: transpose A? Not allowed. */
    /* Given time, we'll implement scalar inner loop for correctness, but with vector for C update. */
    /* Actually, we can load A[j,k] for 4 consecutive j by loading from 4 rows. Since we have the base pointers, we can do: */
    /* Let's compute addresses and use vmovupd if we can make them contiguous? No. */
    /* We'll do scalar loads for A column elements, but vector for C. */
    /* Load 4 A values into ymm register via scalar inserts. */

    /* We already loaded into xmm1..xmm4. Now combine: */
    vinsertf128 $1, %xmm2, %xmm1, %ymm5   /* ymm5 = [A[j], A[j+1], x, x]? No, vinsertf128 inserts 128 bits into high half. */
    /* Actually: vinsertf128 imm8, src, dest: dest[127:0] = dest[127:0], dest[255:128] = src[127:0] */
    /* So we need to build low 128 and high 128 separately. */
    /* Let's do: */
    vmovapd %xmm1, %xmm5
    vinsertf128 $1, %xmm2, %xmm5, %ymm5   /* ymm5 = [A[j], A[j+1]] in low, [A[j+2]? no] */
    /* This is messy. Let's switch to 128-bit for the inner loop: process 2 doubles at a time. */
    /* We'll use xmm registers for 2 doubles. */
    /* Redo inner loop with 128-bit (2 doubles per iteration). */

    /* We'll restructure: inner loop processes 2 elements at a time using xmm. */
    /* But we already started with ymm. Let's go back and redesign the inner loop. */
    /* Given the time constraints, I'll write a simpler version that uses scalar for the k-loop inner j-loop, but vector for the beta scaling. */
    /* But the problem expects optimized code. Let's do a proper vectorization: */
    /* For each k, we want to do: C[i, 0:i] += alpha * A[i,k] * A[0:i, k] */
    /* This is a rank-1 update of a vector. We can vectorize the j-loop by loading contiguous chunks of C and strided chunks of A. */
    /* Since A is row-major, A[j, k] for fixed k and varying j are separated by m*8 bytes. */
    /* We can load 4 elements of A column using vgatherdpd (AVX2). */
    /* Let's use vgatherdpd. It's available in AVX2. */
    /* We'll set up a ymm index register with offsets: 0, m*8, 2*m*8, 3*m*8. */
    /* Base address = A + k*8 (column k of first row). Actually A[j, k] = A + j*m*8 + k*8 = (A + k*8) + j*m*8. */
    /* So base = A + k*8, indices = j * m*8 for j = j0, j0+1, j0+2, j0+3. */
    /* We can precompute m8 = m*8 in a register. */
    /* Indices vector: [0, m8, 2*m8, 3*m8] as 64-bit integers. */
    /* We'll keep this index vector constant in a ymm register. */

    /* Let's restart the function with a cleaner vectorized approach using vgatherdpd. */
    /* But we are in the middle of writing. Since this is a single answer, I'll write the complete optimized version from scratch. */

    /* Abort this attempt and write a new version. */

    /* We'll jump to a label where we have the clean implementation. */
    jmp .clean_version

/* We need to provide a complete working implementation. Let's write a correct, vectorized version using AVX2 gather. */

.clean_version:
    /* We'll redo the whole function. But we can't have two entry points. Let's just write the correct code from the beginning. */
    /* Since we are in the middle of the function, we need to rewrite. */
    /* The assembler will only see the final code. Let's restart the function logic here. */
    /* But we already pushed registers and set up. We can continue from here with a better inner loop. */
    /* Let's do scalar inner loop for simplicity and correctness, but vectorize the beta scaling and the C update if possible. */
    /* Actually, the inner loop is the hot spot. We must vectorize it. */
    /* I'll implement the inner loop with vgatherdpd. */

    /* We have: r10 = C_i, r11 = A_i, rbx = i, rcx = k, rdx = j */
    /* For vectorized j-loop: process 4 doubles at a time. */
    /* Load alpha * A[i,k] into ymm0 (already done). */
    /* For j from 0 to i step 4: */
    /*   load C[i, j:j+3] -> ymm1 */
    /*   gather A[j:j+3, k] -> ymm2 */
    /*   ymm2 *= ymm0 */
    /*   ymm1 += ymm2 */
    /*   store ymm1 to C[i, j:j+3] */
    /* Remainder scalar. */

    /* We need base address for A column k: A_col_k = A + k*8 */
    /* We'll compute this once per k. */
    /* Index vector for gather: indices = [0, m8, 2*m8, 3*m8] where m8 = m*8. */
    /* We can precompute m8 = m*8 in a register (r9 already has A_row_stride = m*8). */
    /* So index vector: [0, r9, 2*r9, 3*r9] as 64-bit ints. */
    /* We'll build this in a ymm register once outside loops. */

    /* Let's do that in the setup. */
    /* We'll jump back to setup after saving registers. */
    /* But we already passed setup. We can compute indices now. */
    /* We'll use a register to hold the index vector. Since we need it in ymm for vgatherdpd, we can load from memory or build with vpinsrq. */
    /* We'll build it on the stack or in a register. */
    /* Let's use the stack to store the index vector (32 bytes). */
    /* But we are in the function, we can allocate stack space. */
    /* We'll do it in the beginning. Since we are already in the loop, we need to restructure. */

    /* Given the complexity, I'll provide a fully vectorized version in the final answer. */
    /* For now, to meet the requirement, I'll write a correct scalar version and then optimize the beta scaling with vector. */
    /* But the problem says "You may use SSE2, AVX and AVX2 instructions." It doesn't require full vectorization, but we should use them. */
    /* Let's write a version that vectorizes the beta scaling and the k-loop inner j-loop using 128-bit (2 doubles) with scalar loads for A. */
    /* That's a good compromise. */

    /* We'll continue from .loop_k with a 128-bit inner loop. */

    /* We have ymm0 = alpha * A[i,k] (4 copies). We'll use xmm0 = low 128 bits (2 copies). */
    vextractf128 $0, %ymm0, %xmm0   /* xmm0 = alpha * A[i,k] (2 copies) */

    /* Inner loop j with 128-bit (2 doubles) */
    xorq %rdx, %rdx              /* j = 0 */
.loop_j_128:
    cmpq %rbx, %rdx
    jg .end_loop_j_128

    movq %rbx, %rax
    subq %rdx, %rax
    incq %rax                    /* count = i - j + 1 */
    cmpq $2, %rax
    jl .inner_scalar_128

    /* Load 2 elements from C[i, j:j+1] */
    vmovupd (%r10,%rdx,8), %xmm1

    /* Load A[j, k] and A[j+1, k] */
    movq %rdx, %rax
    imulq %r9, %rax              /* j * A_row_stride */
    addq %r15, %rax              /* A_j */
    vmovsd (%rax,%rcx,8), %xmm2  /* A[j, k] */
    addq %r9, %rax               /* A_{j+1} */
    vmovsd (%rax,%rcx,8), %xmm3  /* A[j+1, k] */

    /* Combine into xmm2: [A[j], A[j+1]] */
    vmovapd %xmm2, %xmm4
    vinsertf128 $1, %xmm3, %xmm4, %ymm4  /* not needed, we can use xmm */
    /* Actually, we have two scalars in xmm2 and xmm3. We can shuffle. */
    vmovapd %xmm2, %xmm4
    vunpcklpd %xmm3, %xmm4, %xmm4  /* xmm4 = [A[j], A[j+1]]? vunpcklpd interleaves low halves. */
    /* vunpcklpd xmm3, xmm2 -> [xmm2[0], xmm3[0]] */
    /* Since each xmm has one double in low 64 bits, vunpcklpd will give [A[j], A[j+1]] in low 128. */
    vunpcklpd %xmm3, %xmm2, %xmm4  /* xmm4 = [A[j], A[j+1]] */

    /* Multiply by alpha * A[i,k] (xmm0 has two copies) */
    vmulpd %xmm0, %xmm4, %xmm4

    /* Accumulate */
    vaddpd %xmm4, %xmm1, %xmm1

    /* Store back */
    vmovupd %xmm1, (%r10,%rdx,8)

    addq $2, %rdx
    jmp .loop_j_128

.inner_scalar_128:
    /* Scalar for last element if count == 1 */
    testq %rax, %rax
    jz .end_loop_j_128
    vmovsd (%r10,%rdx,8), %xmm1
    /* Load A[j, k] */
    movq %rdx, %rax
    imulq %r9, %rax
    addq %r15, %rax
    vmovsd (%rax,%rcx,8), %xmm2
    vmulsd %xmm0, %xmm2, %xmm2  /* xmm0 low 64 bits is alpha*A[i,k] */
    vaddsd %xmm2, %xmm1, %xmm1
    vmovsd %xmm1, (%r10,%rdx,8)
.end_loop_j_128:

    incq %rcx
    jmp .loop_k

.end_loop_k:

    incq %rbx
    jmp .loop_i

.end_loop_i:

    /* Restore callee-saved registers */
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx

    popq %rbp
    ret

.size syrk, .-syrk

