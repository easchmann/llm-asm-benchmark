#include <immintrin.h>

#define RPARAM0  %rdi  // n
#define RPARAM1  %rsi  // x1
#define RPARAM2  %rdx  // x2
#define RPARAM3  %rcx  // y_1
#define RPARAM4  %r8   // y_2
#define RPARAM5  %r9   // A

#define XMM_N    %xmm0
#define XMM_SUM  %xmm1
#define XMM_SUM2 %xmm2
#define XMM_SUM3 %xmm3
#define XMM_A    %xmm4
#define XMM_Y2   %xmm5
#define XMM_X2   %xmm6

#define VEC_SIZE 2  // double elements per 128-bit vector

.text
.align 16
.globl mvt
.type mvt, @function

mvt:
    // Prologue: save callee-saved registers used
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $32, %rsp        // Align stack to 16 bytes (5*8=40, +32=72 -> 8 mod 16? Wait. RSP is 8 mod 16 on entry. Push 6 regs -> 48 bytes. RSP = 0 mod 16. Sub 32 -> 8 mod 16. Bad. Sub 40 -> 0 mod 16.)
    // Let's just align properly.
    // On entry RSP = 8 mod 16.
    // Push RBP, RBX, R12, R13, R14, R15 (6 regs) -> RSP = 8 - 48 = 8 mod 16? No, 8 - 48 = -40 = 8 mod 16.
    // Need RSP = 0 mod 16 before call or for aligned movaps.
    // We don't call functions. We need aligned stack for local vars if any, or just keep it.
    // Sub 8 to make it 0 mod 16.
    // Actually, standard prologue: push rbp; mov rsp, rbp. Then align.
    // Let's do standard frame pointer.
    // push %rbp
    // mov %rsp, %rbp
    // sub $32, %rsp // 32 bytes local space if needed.
    // But we don't strictly need frame pointer.
    // Let's skip frame pointer, just save regs and align.
    // push %rbx; push %r12; push %r13; push %r14; push %r15 (5 regs = 40 bytes). RSP = 8 - 40 = 8 mod 16.
    // sub $8, %rsp -> RSP = 0 mod 16.
    
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    subq $8, %rsp         // Align stack to 16 bytes

    // Register assignment:
    // RBX = n
    // R12 = x1
    // R13 = x2
    // R14 = y_1
    // R15 = y_2
    // RBP = A (base)
    // RSI = n (loop counter)
    // RDI = row stride (n * 8)
    // RCX, RDX, RAX, R8, R9, R10, R11 scratch

    movq RPARAM0, %rbx        // n
    movq RPARAM1, %r12        // x1
    movq RPARAM2, %r13        // x2
    movq RPARAM3, %r14        // y_1
    movq RPARAM4, %r15        // y_2
    movq RPARAM5, %rbp        // A

    testq %rbx, %rbx
    jle .Lexit

    // Precompute row stride in bytes: n * 8
    leaq (%rbx,%rbx,4), %rdi  // n * 5
    leaq (%rdi,%rdi), %rdi    // n * 10 -> wrong.
    // n * 8 = n << 3
    movq %rbx, %rdi
    salq $3, %rdi             // rdi = n * 8 (row stride)

    // Initialize x2 accumulators to zero (we will add initial x2 later)
    // We use XMM6-XMM15 for x2 accumulators? No, only XMM6-XMM15 are callee saved.
    // We need many accumulators for x2 (one per column).
    // We must spill to stack.
    // Allocate stack space for x2 accumulators: n * 8 bytes.
    // We already subq $8. Need n*8 more.
    // But n is variable. We can't easily allocate variable stack space without frame pointer or careful math.
    // Alternative: Process x2 in blocks? Or use scalar loop for x2?
    // Better: Accumulate x2 in registers for a few columns at a time (blocking).
    // Block size: 4 columns (4 xmm regs).
    // Loop i (rows):
    //   Load y_1[i]
    //   Load x1[i] -> acc1
    //   Load x2[i] -> acc2 (initial value)
    //   Inner loop j (columns) step 2 (vectorized):
    //     Load A[i,j], A[i,j+1]
    //     acc1 += A[i,j]*y1[j] + A[i,j+1]*y1[j+1]
    //     acc2_j += A[i,j]*y2[i]
    //     acc2_j1 += A[i,j+1]*y2[i]
    //   Store x1[i] = acc1
    //   Store x2[j] = acc2_j, x2[j+1] = acc2_j1
    // This requires keeping acc2 for current block of columns in registers.
    // But x2 is updated for ALL columns in EVERY row iteration.
    // So we need to accumulate x2[j] across all rows i.
    // We can process rows in blocks too? No, standard MVT:
    // x1 = A * y1  (row access on A)
    // x2 = A^T * y2 (column access on A)
    // We can fuse them:
    // for i in 0..n-1:
    //   sum1 = 0
    //   for j in 0..n-1:
    //     a = A[i,j]
    //     sum1 += a * y1[j]
    //     x2[j] += a * y2[i]
    //   x1[i] += sum1
    // This is the standard fused loop. x2 is updated with stride 1 in inner loop? No, x2[j] is stride 1.
    // A[i,j] is stride 1 in j. y1[j] stride 1. x2[j] stride 1.
    // This is PERFECT for vectorization.
    // We can vectorize the inner loop over j.
    // We need to hold y2[i] in a register (broadcast).
    // We need to accumulate x1[i] (scalar).
    // We need to accumulate x2[j] (vector).
    // We can process 2 doubles at a time (SSE2) or 4 (AVX/AVX2).
    // Let's use AVX2 (YMM, 4 doubles).
    // Requires AVX2. Problem says "may use SSE2, AVX and AVX2".
    // We'll write AVX2 version (VEX encoded).
    // Registers:
    // YMM0: y2_i (broadcast)
    // YMM1: y1 vector
    // YMM2: A vector
    // YMM3: x2 accumulator vector
    // YMM4: x2 accumulator vector (next chunk)
    // ... up to YMM15.
    // We can keep 8 x2 accumulators in YMM0-YMM7? No, YMM0 used for y2.
    // YMM1-YMM12 for x2 accumulators (12 * 4 = 48 doubles).
    // YMM13 for y1 load? No.
    // Loop j step 48? Or just loop j step 4, reload accumulators from stack.
    // Spilling 12 YMM regs per outer iteration is expensive.
    // Better: Process inner loop in chunks that fit in registers.
    // Outer loop i.
    //   Load y2[i] -> broadcast YMM0
    //   Load x1[i] -> scalar (xmm)
    //   Inner loop j = 0 to n-1 step BLOCK (e.g. 4*4=16 doubles = 4 YMMs)
    //     Load 4 YMM x2 accumulators from stack (x2 + j)
    //     Load 4 YMM y1 from memory (y1 + j)
    //     Load 4 YMM A from memory (A + i*n + j)
    //     FMA: x2_acc += A * y2_i
    //     FMA: x1_acc += A * y1
    //     Store 4 YMM x2 accumulators to stack (x2 + j)
    //   Store x1[i]
    // This reloads/stores x2 accumulators every inner chunk iteration.
    // But x2 is written once per row. Total memory traffic: Read x2 (n*8), Write x2 (n*8) per row -> 2*n^2*8 bytes. Same as naive.
    // Can we keep x2 in registers across i?
    // Only 16 YMM regs. n can be large.
    // If n <= 16*4 = 64, we can keep all in regs.
    // General n: Must spill.
    // Standard approach: Blocking on i (rows) for x2? No, x2 is column result.
    // Actually, the fused loop is standard.
    // Let's implement AVX2 version with inner loop step 4 (one YMM).
    // Use 4 YMM accumulators for x2 (software pipelining / unrolling 4x).
    // YMM1, YMM2, YMM3, YMM4 for x2 accumulators.
    // YMM5 for y1 load.
    // YMM6 for A load.
    // YMM0 for y2 broadcast.
    // YMM7 for x1 accumulator (scalar in lower 64 bits, or use XMM).
    // Wait, x1 is scalar per row. Use XMM7 for x1 sum.
    // Loop j step 16 (4 YMMs).
    // This reduces loop overhead.

    // Check for AVX2 support? Assume yes per instructions.
    // We need VEX prefixes. Gas handles `vmovapd`, `vfmadd231pd` etc.

    // Stack layout after alignment:
    // 0(%rsp) ... saved regs space? We pushed 5 regs + 8 pad = 48 bytes.
    // We need space for x2 accumulators if we block outer loop? No, we stream x2.
    // We don't need stack space for arrays, just spill slots if register pressure.
    // With 4 x2 accumulators + 1 y2 + 1 y1 + 1 A + 1 x1 = 8 YMMs. Plenty.

    // Setup:
    // rdi = row_stride (n*8)
    // rbx = n
    // r12 = x1
    // r13 = x2
    // r14 = y_1
    // r15 = y_2
    // rbp = A

    vxorpd %ymm7, %ymm7, %ymm7   // x1 accumulator (use low 64 bits)

    movq %rbx, %rsi              // rsi = n (outer loop counter)
    xorq %rax, %rax              // rax = i = 0

.Louter_loop:
    // Load y2[i]
    vmovsd (%r15,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0    // ymm0 = y2[i] broadcast

    // Load x1[i] initial value
    vmovsd (%r12,%rax,8), %xmm7  // xmm7[0] = x1[i]

    // Inner loop j
    xorq %rdx, %rdx              // rdx = j = 0
    // Address of A[i,0] = A + i * n * 8 = rbp + rax * rdi
    leaq (%rbp,%rax,8), %rcx     // rcx = A + i*8? No. rdi = n*8.
    // A[i,j] = rbp + i*(n*8) + j*8 = rbp + rax*rdi + rdx*8
    // Better: keep base_A_i = rbp + rax*rdi in a register.
    imulq %rdi, %rax, %r8        // r8 = i * row_stride
    addq %rbp, %r8               // r8 = &A[i][0]

    // Prefetch? No.

    // Unroll inner loop by 4 (4 YMM = 16 doubles)
    // Check n >= 16? Handle remainder.
    // We'll do a main vector loop (step 16), then remainder loop (step 2), then scalar.
    
    // Calculate limit for vector loop: n & ~15
    movq %rbx, %r9
    andq $-16, %r9               // r9 = n_vec_limit
    jmp .Linner_vec_check

.align 16
.Linner_vec_loop:
    // Load 4 x2 accumulators from x2 + j
    vmovapd (%r13,%rdx,8), %ymm1
    vmovapd 32(%r13,%rdx,8), %ymm2
    vmovapd 64(%r13,%rdx,8), %ymm3
    vmovapd 96(%r13,%rdx,8), %ymm4

    // Load 4 y1 vectors
    vmovapd (%r14,%rdx,8), %ymm5
    vmovapd 32(%r14,%rdx,8), %ymm6
    vmovapd 64(%r14,%rdx,8), %ymm8
    vmovapd 96(%r14,%rdx,8), %ymm9

    // Load 4 A vectors
    vmovapd (%r8,%rdx,8), %ymm10
    vmovapd 32(%r8,%rdx,8), %ymm11
    vmovapd 64(%r8,%rdx,8), %ymm12
    vmovapd 96(%r8,%rdx,8), %ymm13

    // x2 += A * y2_i
    vfmadd231pd %ymm0, %ymm10, %ymm1
    vfmadd231pd %ymm0, %ymm11, %ymm2
    vfmadd231pd %ymm0, %ymm12, %ymm3
    vfmadd231pd %ymm0, %ymm13, %ymm4

    // x1 += A * y1 (horizontal sum later)
    // We can accumulate dot products in ymm5-ymm8? Or use separate regs.
    // vfmadd231pd %ymm5, %ymm10, %ymm5  // ymm5 = A*y1
    // But we need to sum them horizontally at end.
    // Better: accumulate in ymm14 (sum of A*y1)
    // Initialize ymm14 to 0 before loop.
    // vfmadd231pd %ymm5, %ymm10, %ymm14
    // Wait, vfmadd231pd a, b, c -> c = a*b + c.
    // We want sum(A * y1). So c += a * b.
    // vfmadd231pd %ymm10, %ymm5, %ymm14  // ymm14 += A * y1
    
    vfmadd231pd %ymm10, %ymm5, %ymm14
    vfmadd231pd %ymm11, %ymm6, %ymm14
    vfmadd231pd %ymm12, %ymm8, %ymm14
    vfmadd231pd %ymm13, %ymm9, %ymm14

    // Store x2 accumulators
    vmovapd %ymm1, (%r13,%rdx,8)
    vmovapd %ymm2, 32(%r13,%rdx,8)
    vmovapd %ymm3, 64(%r13,%rdx,8)
    vmovapd %ymm4, 96(%r13,%rdx,8)

    addq $16, %rdx

.Linner_vec_check:
    cmpq %r9, %rdx
    jl .Linner_vec_loop

    // Remainder loop: step 2 (SSE/128-bit) or 4 (AVX 128-bit)
    // Let's do step 4 (AVX 256-bit) for remainder 4, then 2, then 1.
    // But we used YMM14 for x1 sum. Need to handle remainder.
    // Move ymm14 to xmm7? No, keep vector.
    
    // Remainder 4 (one YMM)
    movq %rbx, %r9
    andq $-4, %r9               // r9 = n_ymm_limit
    cmpq %r9, %rdx
    jge .Lremainder_2
    
    vmovapd (%r13,%rdx,8), %ymm1
    vmovapd (%r14,%rdx,8), %ymm5
    vmovapd (%r8,%rdx,8), %ymm10
    
    vfmadd231pd %ymm0, %ymm10, %ymm1
    vfmadd231pd %ymm10, %ymm5, %ymm14
    
    vmovapd %ymm1, (%r13,%rdx,8)
    addq $4, %rdx

.Lremainder_2:
    // Remainder 2 (XMM)
    movq %rbx, %r9
    andq $-2, %r9
    cmpq %r9, %rdx
    jge .Lremainder_1
    
    vmovapd (%r13,%rdx,8), %xmm1
    vmovapd (%r14,%rdx,8), %xmm5
    vmovapd (%r8,%rdx,8), %xmm10
    
    vfmadd231pd %xmm0, %xmm10, %xmm1
    vfmadd231pd %xmm10, %xmm5, %xmm14
    
    vmovapd %xmm1, (%r13,%rdx,8)
    addq $2, %rdx

.Lremainder_1:
    cmpq %rbx, %rdx
    jge .Linner_done
    
    // Scalar remainder
    vmovsd (%r13,%rdx,8), %xmm1
    vmovsd (%r14,%rdx,8), %xmm5
    vmovsd (%r8,%rdx,8), %xmm10
    
    vmulsd %xmm0, %xmm10, %xmm2
    vaddsd %xmm2, %xmm1, %xmm1
    vmulsd %xmm10, %xmm5, %xmm2
    vaddsd %xmm2, %xmm14, %xmm14  // xmm14 low holds sum
    
    vmovsd %xmm1, (%r13,%rdx,8)
    incq %rdx

.Linner_done:
    // Horizontal sum of ymm14 (x1 accumulator) + xmm7 (initial x1[i])
    // ymm14 has 4 partial sums.
    vextractf128 $1, %ymm14, %xmm1
    vaddpd %xmm1, %xmm14, %xmm14
    vhaddpd %xmm14, %xmm14, %xmm14
    vaddsd %xmm14, %xmm7, %xmm7   // xmm7 = x1[i] + sum
    
    // Store x1[i]
    vmovsd %xmm7, (%r12,%rax,8)
    
    // Next row
    incq %rax
    cmpq %rbx, %rax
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

