#include <immintrin.h>

#define RPARAM0  %rdi  // n
#define RPARAM1  %rsi  // x1
#define RPARAM2  %rdx  // x2
#define RPARAM3  %rcx  // y_1
#define RPARAM4  %r8   // y_2
#define RPARAM5  %r9   // A

.text
.align 16
.globl mvt
.type mvt, @function

mvt:
    // Prologue: save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp         // Align stack to 16 bytes (6 pushes = 48 bytes, +8 = 56, 16-byte aligned)

    // Register assignment:
    // RBX = n
    // R12 = x1
    // R13 = x2
    // R14 = y_1
    // R15 = y_2
    // RBP = A (base)
    // RDI = row stride (n * 8)
    // RSI = outer loop counter (i)
    // RDX = inner loop counter (j)
    // RCX, RAX, R8, R9, R10, R11 scratch

    movq RPARAM0, %rbx        // n
    movq RPARAM1, %r12        // x1
    movq RPARAM2, %r13        // x2
    movq RPARAM3, %r14        // y_1
    movq RPARAM4, %r15        // y_2
    movq RPARAM5, %rbp        // A

    testq %rbx, %rbx
    jle .Lexit

    // Precompute row stride in bytes: n * 8
    movq %rbx, %rdi
    salq $3, %rdi             // rdi = n * 8 (row stride)

    // Clear YMM14 for x1 dot product accumulation (used in inner loop)
    vxorpd %ymm14, %ymm14, %ymm14

    movq %rbx, %rsi           // rsi = n (outer loop limit)
    xorq %rax, %rax           // rax = i = 0

.Louter_loop:
    // Load y2[i] and broadcast to YMM0
    vmovsd (%r15,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    // Load initial x1[i] into XMM7 (low 64 bits)
    vmovsd (%r12,%rax,8), %xmm7

    // Compute base address of A[i][0]: rbp + i * row_stride
    imulq %rdi, %rax, %r8     // r8 = i * row_stride
    addq %rbp, %r8            // r8 = &A[i][0]

    // Inner loop over j, step 16 (4 YMM vectors = 16 doubles)
    xorq %rdx, %rdx           // rdx = j = 0
    movq %rbx, %r9
    andq $-16, %r9            // r9 = n_vec_limit (largest multiple of 16 <= n)
    jmp .Linner_vec_check

.align 16
.Linner_vec_loop:
    // Load 4 x2 accumulators (16 doubles)
    vmovapd (%r13,%rdx,8), %ymm1
    vmovapd 32(%r13,%rdx,8), %ymm2
    vmovapd 64(%r13,%rdx,8), %ymm3
    vmovapd 96(%r13,%rdx,8), %ymm4

    // Load 4 y1 vectors
    vmovapd (%r14,%rdx,8), %ymm5
    vmovapd 32(%r14,%rdx,8), %ymm6
    vmovapd 64(%r14,%rdx,8), %ymm8
    vmovapd 96(%r14,%rdx,8), %ymm9

    // Load 4 A matrix vectors
    vmovapd (%r8,%rdx,8), %ymm10
    vmovapd 32(%r8,%rdx,8), %ymm11
    vmovapd 64(%r8,%rdx,8), %ymm12
    vmovapd 96(%r8,%rdx,8), %ymm13

    // x2 += A * y2[i]   (vfmadd231pd: dst = src1 * src2 + dst; here dst=x2_acc, src1=y2_i, src2=A)
    vfmadd231pd %ymm0, %ymm10, %ymm1
    vfmadd231pd %ymm0, %ymm11, %ymm2
    vfmadd231pd %ymm0, %ymm12, %ymm3
    vfmadd231pd %ymm0, %ymm13, %ymm4

    // Accumulate x1 dot product: sum += A * y1
    // vfmadd231pd %ymm10, %ymm5, %ymm14  -> ymm14 += A * y1
    vfmadd231pd %ymm10, %ymm5, %ymm14
    vfmadd231pd %ymm11, %ymm6, %ymm14
    vfmadd231pd %ymm12, %ymm8, %ymm14
    vfmadd231pd %ymm13, %ymm9, %ymm14

    // Store updated x2 accumulators
    vmovapd %ymm1, (%r13,%rdx,8)
    vmovapd %ymm2, 32(%r13,%rdx,8)
    vmovapd %ymm3, 64(%r13,%rdx,8)
    vmovapd %ymm4, 96(%r13,%rdx,8)

    addq $16, %rdx

.Linner_vec_check:
    cmpq %r9, %rdx
    jl .Linner_vec_loop

    // Remainder loop: step 4 (one YMM)
    movq %rbx, %r9
    andq $-4, %r9               // r9 = n_ymm_limit
    cmpq %r9, %rdx
    jge .Lremainder_2

.Lremainder_4_loop:
    vmovapd (%r13,%rdx,8), %ymm1
    vmovapd (%r14,%rdx,8), %ymm5
    vmovapd (%r8,%rdx,8), %ymm10

    vfmadd231pd %ymm0, %ymm10, %ymm1
    vfmadd231pd %ymm10, %ymm5, %ymm14

    vmovapd %ymm1, (%r13,%rdx,8)
    addq $4, %rdx
    cmpq %r9, %rdx
    jl .Lremainder_4_loop

.Lremainder_2:
    // Remainder 2 (XMM / 128-bit)
    movq %rbx, %r9
    andq $-2, %r9
    cmpq %r9, %rdx
    jge .Lremainder_1

.Lremainder_2_loop:
    vmovapd (%r13,%rdx,8), %xmm1
    vmovapd (%r14,%rdx,8), %xmm5
    vmovapd (%r8,%rdx,8), %xmm10

    vfmadd231pd %xmm0, %xmm10, %xmm1
    vfmadd231pd %xmm10, %xmm5, %xmm14

    vmovapd %xmm1, (%r13,%rdx,8)
    addq $2, %rdx
    cmpq %r9, %rdx
    jl .Lremainder_2_loop

.Lremainder_1:
    // Remainder 1 (scalar)
    cmpq %rbx, %rdx
    jge .Linner_done

.Lremainder_1_loop:
    vmovsd (%r13,%rdx,8), %xmm1
    vmovsd (%r14,%rdx,8), %xmm5
    vmovsd (%r8,%rdx,8), %xmm10

    vmulsd %xmm0, %xmm10, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm10, %xmm5, %xmm2
    vaddsd %xmm2, %xmm14, %xmm14  // accumulate into low 64 bits of ymm14

    vmovsd %xmm1, (%r13,%rdx,8)
    incq %rdx
    cmpq %rbx, %rdx
    jl .Lremainder_1_loop

.Linner_done:
    // Horizontal sum of YMM14 (4 partial sums) into XMM14 low
    vextractf128 $1, %ymm14, %xmm1
    vaddpd %xmm1, %xmm14, %xmm14
    vhaddpd %xmm14, %xmm14, %xmm14
    // Add initial x1[i] (in xmm7)
    vaddsd %xmm14, %xmm7, %xmm7

    // Store result x1[i]
    vmovsd %xmm7, (%r12,%rax,8)

    // Clear YMM14 for next row
    vxorpd %ymm14, %ymm14, %ymm14

    // Next row
    incq %rax
    cmpq %rsi, %rax
    jl .Louter_loop

.Lexit:
    addq $8, %rsp
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret

.size mvt, .-mvt
