    .text
    .globl gemm
    .type gemm, @function

# void gemm(long ni, long nj, long nk,
#           double alpha, double beta,
#           double *C, const double *A, const double *B)
#
# SysV AMD64 ABI:
#   rdi = ni
#   rsi = nj
#   rdx = nk
#   xmm0 = alpha
#   xmm1 = beta
#   rcx  = C
#   r8   = A
#   r9   = B
#
# Row-major:
#   A is ni x nk (element (i,k) at A[i*nk + k])
#   B is nk x nj (element (k,j) at B[k*nj + j])
#   C is ni x nj (element (i,j) at C[i*nj + j])
# Computes C = alpha * A*B + beta * C

gemm:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Preserve arguments
    movq    %rdi, %r10      # ni
    movq    %rsi, %r11      # nj
    movq    %rdx, %r12      # nk
    movq    %rcx, %r13      # C
    movq    %r8,  %r14      # A
    movq    %r9,  %r15      # B
    subq    $16, %rsp
    movsd   %xmm0, 0(%rsp)  # alpha
    movsd   %xmm1, 8(%rsp)  # beta

    # ---- Scale C by beta ----
    movsd   8(%rsp), %xmm0   # xmm0 = beta

    # Skip scaling entirely if beta == 1.0
    movsd   .Lone(%rip), %xmm2
    ucomisd %xmm0, %xmm2
    je      .Lscal_done

    # Count = ni * nj
    movq    %r10, %rax
    imulq   %r11, %rax
    movq    %rax, %rcx      # for tail count later
    movq    %r13, %rsi      # ptr to C

    movq    %rax, %rdx
    shrq    $1, %rdx        # full pairs of 2
    jz      .Lscal_tail

    movsd   %xmm0, %xmm3
    unpcklpd %xmm3, %xmm3   # both lanes = beta

.Lscal_vec:
    movupd  (%rsi), %xmm2
    mulpd   %xmm3, %xmm2
    movupd  %xmm2, (%rsi)
    addq    $16, %rsi
    subq    $1, %rdx
    jnz     .Lscal_vec

.Lscal_tail:
    andq    $1, %rcx
    jz      .Lscal_done

    movsd   (%rsi), %xmm2
    mulsd   %xmm0, %xmm2
    movsd   %xmm2, (%rsi)

.Lscal_done:

    # ---- Main triple loop ----
    movsd   0(%rsp), %xmm3   # xmm3 = alpha

    xorq    %rbx, %rbx       # i = 0

.Li_loop:
    cmpq    %r10, %rbx
    jge     .Lmain_done

    # A_row_base = A + i*nk
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r14, %rax, 8), %r8

    # C_row_base = C + i*nj
    movq    %rbx, %rax
    imulq   %r11, %rax
    leaq    (%r13, %rax, 8), %r9

    xorq    %rbp, %rbp       # j = 0

.Lj_loop:
    cmpq    %r11, %rbp
    jge     .Lj_done

    # B_col_start = B + j  (B[k][j] = B + k*nj + j)
    leaq    (%r15, %rbp, 8), %rsi

    # C element pointer = C_row_base + j
    leaq    (%r9, %rbp, 8), %rdi   # reuse rdi as C element ptr

    # Walk pointer for A (start of this row)
    movq    %r8, %rax       # rax = A walk pointer
    # Wait — but rax is used in previous line only as scrut. Let's just use a fixed register.

Let me actually simplify: use rdx for the A walk pointer and rsi for B walk, and use rax as the k counter. Or reverse. Let me use `rdx` for A walk (not needed elsewhere) — but rdx is used as k counter. Let me use `rax` as k counter and `rdx` as A walk.

Actually let me just use fixed registers: rax = A walk ptr, rdx = B walk ptr... but each iteration we need to advance both.

Actually the leftover check: I want to keep everything clear. Let me use:
- rsi = A walk (from A_row_base)
- rdx = B walk (from B_col_start)

But rsi is already used. Let me shift to different registers.

Actually simpler approach: just compute addresses via imulq every iteration (slower but correct and simpler code). But since we're going for clarity, let me just use two walk pointers in caller scratch registers `rax` and `rdx` and use `rcx` for the loop counter.

Final plan:

