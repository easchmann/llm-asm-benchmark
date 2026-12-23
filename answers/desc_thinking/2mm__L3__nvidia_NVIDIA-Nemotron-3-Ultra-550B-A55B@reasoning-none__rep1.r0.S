#include <immintrin.h>

# Function: void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#                    double *tmp, const double *A, const double *B, const double *C, double *D)
# Implements D = beta * D + alpha * A * B * C using tmp (size ni*nj) as scratch.
# Matrices are row-major: A(ni x nk), B(nk x nj), C(nj x nl), D(ni x nl), tmp(ni x nj)

.global mm2
.section .text
.align 16
mm2:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Argument mapping (System V AMD64 ABI):
    # RDI  = ni, RSI = nj, RDX = nk, RCX = nl
    # R8   = alpha, R9 = beta
    # Stack: 8(%rsp) saved rbp, 16(%rsp) rbx, 24(%rsp) r12, 32(%rsp) r13, 40(%rsp) r14, 48(%rsp) r15
    #         56(%rsp) return address
    #         64(%rsp) tmp, 72(%rsp) A, 80(%rsp) B, 88(%rsp) C, 96(%rsp) D

    movq    %rdi, %r12       # r12 = ni
    movq    %rsi, %r13       # r13 = nj
    movq    %rdx, %r14       # r14 = nk
    movq    %rcx, %r15       # r15 = nl

    # Load scalar arguments
    movsd   %xmm0, .LCalpha(%rip)   # Store alpha to memory for broadcast
    movsd   %xmm1, .LCbeta(%rip)    # Store beta to memory for broadcast

    # Load pointer arguments from stack
    movq    64(%rsp), %r8    # r8  = tmp
    movq    72(%rsp), %r9    # r9  = A
    movq    80(%rsp), %r10   # r10 = B
    movq    88(%rsp), %r11   # r11 = C
    movq    96(%rsp), %rax   # rax = D

    # Broadcast alpha and beta to YMM registers
    vbroadcastsd .LCalpha(%rip), %ymm0   # ymm0 = alpha
    vbroadcastsd .LCbeta(%rip),  %ymm1   # ymm1 = beta

    # -------------------------------------------------------------------------
    # Step 1: tmp = alpha * A * B   (tmp is ni x nj)
    # Loop over i (rows of A)
    # -------------------------------------------------------------------------
    xorq    %rdi, %rdi          # i = 0
.loop_i:
    cmpq    %r12, %rdi
    jge     .done_AB

    # tmp_row = r8 + i * nj * 8
    movq    %rdi, %rcx
    imulq   %r13, %rcx          # rcx = i * nj
    leaq    (%r8,%rcx,8), %rbx  # rbx = &tmp[i*nj]

    # For each k, load A[i,k], broadcast, multiply B[k,:] row, accumulate
    xorq    %rsi, %rsi          # k = 0
.loop_k:
    cmpq    %r14, %rsi
    jge     .next_i

    # Load A[i,k]
    movq    %rdi, %rdx
    imulq   %r14, %rdx          # rdx = i * nk
    addq    %rsi, %rdx          # rdx = i*nk + k
    vmovsd  (%r9,%rdx,8), %xmm2
    vbroadcastsd %xmm2, %ymm2   # ymm2 = A[i,k]

    # B row pointer: B + k * nj
    movq    %rsi, %rdx
    imulq   %r13, %rdx          # rdx = k * nj
    leaq    (%r10,%rdx,8), %rdx # rdx = &B[k*nj]

    # Vectorized inner loop over j (columns of B)
    xorq    %rcx, %rcx          # j = 0
.loop_j_vec:
    leaq    (%rcx,8), %rdx
    cmpq    %r13, %rdx
    jg      .loop_j_scalar

    vmovupd (%r10,%rcx,8), %ymm3        # load 4 doubles from B
    vmulpd  %ymm2, %ymm3, %ymm3         # multiply by A[i,k]
    vaddpd  (%rbx,%rcx,8), %ymm3, %ymm3 # accumulate into tmp
    vmovupd %ymm3, (%rbx,%rcx,8)        # store
    addq    $4, %rcx
    jmp     .loop_j_vec

.loop_j_scalar:
    cmpq    %r13, %rcx
    jge     .next_k
    vmovsd  (%r10,%rcx,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vaddsd  (%rbx,%rcx,8), %xmm3, %xmm3
    vmovsd  %xmm3, (%rbx,%rcx,8)
    incq    %rcx
    jmp     .loop_j_scalar

.next_k:
    incq    %rsi
    jmp     .loop_k

.next_i:
    incq    %rdi
    jmp     .loop_i

.done_AB:
    # Scale tmp by alpha
    xorq    %rdi, %rdi          # i = 0
.scale_i:
    cmpq    %r12, %rdi
    jge     .done_scale

    movq    %rdi, %rcx
    imulq   %r13, %rcx
    leaq    (%r8,%rcx,8), %rbx

    xorq    %rsi, %rsi          # j = 0
.scale_j_vec:
    leaq    (%rsi,8), %rcx
    cmpq    %r13, %rcx
    jg      .scale_j_scalar

    vmovupd (%rbx,%rsi,8), %ymm2
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd %ymm2, (%rbx,%rsi,8)
    addq    $4, %rsi
    jmp     .scale_j_vec

.scale_j_scalar:
    cmpq    %r13, %rsi
    jge     .next_scale_i
    vmovsd  (%rbx,%rsi,8), %xmm2
    vmulsd  %xmm0, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx,%rsi,8)
    incq    %rsi
    jmp     .scale_j_scalar

.next_scale_i:
    incq    %rdi
    jmp     .scale_i

.done_scale:
    # -------------------------------------------------------------------------
    # Step 2: D = beta * D + tmp * C
    # tmp is ni x nj, C is nj x nl, D is ni x nl
    # -------------------------------------------------------------------------
    xorq    %rdi, %rdi          # i = 0
.loop_i2:
    cmpq    %r12, %rdi
    jge     .done_all

    # D row pointer
    movq    %rdi, %rcx
    imulq   %r15, %rcx
    leaq    (%rax,%rcx,8), %rbx     # rbx = &D[i*nl]

    # tmp row pointer
    movq    %rdi, %rcx
    imulq   %r13, %rcx
    leaq    (%r8,%rcx,8), %r10      # r10 = &tmp[i*nj]

    xorq    %rsi, %rsi          # l = 0 (column of D/C)
.loop_l:
    cmpq    %r15, %rsi
    jge     .next_i2

    # Initialize accumulator with beta * D[i,l]
    vmovsd  (%rbx,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2       # xmm2 = beta * D[i,l]

    # Dot product tmp[i,:] * C[:,l]
    xorq    %rdx, %rdx          # j = 0
.loop_j_dot:
    cmpq    %r13, %rdx
    jge     .store_D

    # Load tmp[i,j]
    vmovsd  (%r10,%rdx,8), %xmm3

    # Load C[j,l]
    movq    %rdx, %rcx
    imulq   %r15, %rcx
    addq    %rsi, %rcx
    vmovsd  (%r11,%rcx,8), %xmm4

    # Multiply and accumulate
    vmulsd  %xmm3, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2

    incq    %rdx
    jmp     .loop_j_dot

.store_D:
    vmovsd  %xmm2, (%rbx,%rsi,8)
    incq    %rsi
    jmp     .loop_l

.next_i2:
    incq    %rdi
    jmp     .loop_i2

.done_all:
    # Restore registers and return
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.section .rodata
.align 16
.LCalpha:
    .quad 0
.LCbeta:
    .quad 0
