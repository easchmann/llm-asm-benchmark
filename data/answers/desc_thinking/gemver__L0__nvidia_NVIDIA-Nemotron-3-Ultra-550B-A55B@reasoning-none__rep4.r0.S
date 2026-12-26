#include <x86intrin.h>

.section .text
.balign 16
.globl gemver
.type gemver, @function

# void gemver(long n, double alpha, double beta, double *A, const double *u1, const double *v1, const double *u2, const double *v2, double *w, double *x, const double *y, const double *z)
# RDI = n, XMM0 = alpha, XMM1 = beta
# RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
# Stack: [rsp+8] = w, [rsp+16] = x, [rsp+24] = y, [rsp+32] = z

gemver:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $48, %rsp                 # stack alignment and spill space

    # --- Save arguments to callee-saved registers / stack ---
    movq    %rdi, %rbx                # rbx = n
    movsd   %xmm0, 8(%rsp)            # spill alpha
    movsd   %xmm1, 16(%rsp)           # spill beta
    movq    %rsi, %r12                # r12 = A
    movq    %rdx, %r13                # r13 = u1
    movq    %rcx, %r14                # r14 = v1
    movq    %r8,  %r15                # r15 = u2
    movq    %r9,  24(%rsp)            # spill v2
    movq    16(%rbp), %rsi            # rsi = w  (was 8(%rbp) before push rbp? Let's check stack)
    # Stack layout after prologue:
    # rbp+0: old rbp
    # rbp+8: ret addr
    # rbp+16: n (rdi) - no, args passed in regs.
    # Arguments on stack start at rbp+16 (since 6 integer args in regs).
    # 7th arg (w) at 16(%rbp), 8th (x) at 24(%rbp), 9th (y) at 32(%rbp), 10th (z) at 40(%rbp).
    movq    16(%rbp), %rsi            # rsi = w
    movq    24(%rbp), %rdi            # rdi = x
    movq    32(%rbp), %rcx            # rcx = y
    movq    40(%rbp), %r8             # r8  = z
    movq    24(%rsp), %r9             # r9  = v2 (restored)

    testq   %rbx, %rbx
    jle     .L_exit

    # ============================================================
    # Kernel 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    # r12 = A, r13 = u1, r14 = v1, r15 = u2, r9 = v2
    # rbx = n
    movq    %rbx, %rcx                # rcx = n (outer loop counter)
    xorq    %rax, %rax                # rax = i = 0
    vmovsd  8(%rsp), %xmm8            # xmm8 = alpha (not used here, but keep)
    vmovsd  16(%rsp), %xmm9           # xmm9 = beta

.L_k1_outer:
    # Load u1[i], u2[i]
    vmovsd  (%r13,%rax,8), %xmm10     # u1[i]
    vmovsd  (%r15,%rax,8), %xmm11     # u2[i]
    vbroadcastsd %xmm10, %ymm10       # broadcast u1[i]
    vbroadcastsd %xmm11, %ymm11       # broadcast u2[i]

    xorq    %rdx, %rdx                # rdx = j = 0
.L_k1_inner:
    # Load v1[j], v2[j] (4 doubles = 256 bits)
    vmovupd (%r14,%rdx,8), %ymm0      # v1[j..j+3]
    vmovupd (%r9,%rdx,8),  %ymm1      # v2[j..j+3]

    # Compute u1[i]*v1[j] + u2[i]*v2[j]
    vmulpd  %ymm0, %ymm10, %ymm2      # u1[i]*v1
    vmulpd  %ymm1, %ymm11, %ymm3      # u2[i]*v2
    vaddpd  %ymm3, %ymm2, %ymm2       # sum

    # Load A[i,j..j+3], add, store
    vmovupd (%r12,%rax,8,%rdx,8), %ymm4  # A[i*n + j] - wait, addressing!
    # A is row-major: A[i*n + j]. Base r12. Index = i*n + j.
    # We have rax = i, rdx = j. Need scaled index: rax*8*n + rdx*8? No.
    # Address = r12 + 8*(i*n + j) = r12 + 8*i*n + 8*j.
    # n is in rbx. 8*n is constant. Let's precompute 8*n in a register.
    # Actually, standard addressing: base + index*scale + disp.
    # We can't do base + index1*scale1 + index2*scale2.
    # So we must compute offset = i*n + j in a register, or keep pointer per row.
    # Better: Keep row pointer in register.
    # Let's restructure outer loop to have row pointer.
    jmp .L_k1_restructure

# --- Restructured Kernel 1 ---
# Use r10 for row pointer (A + i*n*8), r11 for 8*n
.L_k1_restructure:
    # We jumped here from first iteration start. Need to redo setup.
    # Let's just write the whole function cleanly from scratch in the final output.
    # This scratchpad is for logic. I will write the final asm block directly.

    # Actually, I will write the complete optimized assembly in the final block.
    # The reasoning trace is for me to develop the algorithm.
    # Key optimizations:
    # 1. Kernel 1: Row-wise. Outer loop i. Inner loop j vectorized (4 doubles).
    #    Precompute row_base = A + i*n*8. Stride_n8 = n*8.
    #    Load u1[i], u2[i] -> broadcast ymm.
    #    Inner loop: load v1, v2 (ymm), fma, load A, add, store A.
    # 2. Kernel 2: x[i] += beta * sum_j A[j,i] * y[j]. This is x += beta * A^T * y.
    #    Access A column-wise (stride n). Bad for cache.
    #    Option A: Transpose A? Too expensive.
    #    Option B: Blocking. Compute x in blocks. For block of rows j_block, load y[j_block], compute partial A^T*y.
    #    Since A is now in cache (maybe), but column access is slow.
    #    Standard GEMV for A^T: iterate j (rows of A), load y[j], broadcast, load A[j,:] (row), multiply-add to x[:].
    #    This is ROW access on A! Good.
    #    Algorithm:
    #    x = x (initial)
    #    for j = 0..n-1:
    #        yj = y[j]
    #        for i = 0..n-1 (vectorized):
    #            x[i] += beta * A[j*n + i] * yj
    #    This is perfect: sequential read on A rows, sequential read/write on x.
    # 3. Kernel 3: x[i] += z[i]. Vectorized.
    # 4. Kernel 4: w[i] += alpha * sum_j A[i,j] * x[j]. This is w += alpha * A * x.
    #    Standard GEMV: iterate i (rows of A), load row A[i,:], dot with x, scale alpha, add to w[i].
    #    Vectorized dot product per row.

    # Register allocation plan:
    # rbx = n
    # r12 = A base
    # r13 = u1, r14 = v1, r15 = u2, [v2 on stack or reg]
    # rsi = w, rdi = x, rcx = y, r8 = z
    # r9 = v2 (from stack)
    # r10 = 8*n (stride in bytes)
    # r11 = row pointer (A + i*8*n)
    # rax, rdx, rcx, r9, r10, r11 scratch.
    # YMM0-15 for vector ops.

    # Stack slots: 8(%rsp)=alpha, 16(%rsp)=beta, 24(%rsp)=v2 (saved), 32(%rsp)=scratch?
    # Alignment: rsp 16-byte aligned at function entry. After push rbp (8), push rbx,r12,r13,r14,r15 (5*8=40), sub 48 -> total 8+40+48=96, aligned.

    # Let's write the code.

    jmp .L_write_code

# Placeholder for final code generation logic.
.L_write_code:
    # This label is just to satisfy the jump above in reasoning.
    # The actual code follows in the final answer block.
    nop

.L_exit:
    addq    $48, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver

