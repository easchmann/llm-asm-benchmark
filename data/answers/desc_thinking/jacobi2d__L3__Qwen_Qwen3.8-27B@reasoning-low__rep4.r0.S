    .file   "jacobi2d.S"

    .section .rodata
    .align 16
.LC0:
    .double 0.2, 0.2

    .text
    .globl  jacobi2d
    .type   jacobi2d, @function
    .size   jacobi2d, .-jacobi2d

# void jacobi2d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

jacobi2d:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rsp, %rbp

    movq    %rdi, %r8           # r8  = tsteps
    movq    %rsi, %r9           # r9  = n
                                # rdx = A, rcx = B (unchanged)

    # Precompute loop bounds
    leaq    -2(%rsi), %r12     # r12 = n - 2  (interior count per dimension)
    movq    %r12, %r13
    shrq    $1, %r13           # r13 = (n-2)/2 (AVX2 vector iterations per row)

    # Load the 0.2 constant (128-bit: two copies for vmulpd)
    vmovupd .LC0(%rip), %xmm15

# ===================================================================
# Outer loop: tsteps iterations
# ===================================================================
.tsteps_loop:

    # ---- Phase 1: B = f(A)  (src = A, dst = B) ----
    movq    %rdx, %r14         # r14 = src base
    movq    %rcx, %r15         # r15 = dst base
    movq    %r9, %rax
    shlq    $3, %rax           # rax = 8*n (row stride in bytes)
    addq    %rax, %r14         # r14 = A + 8n  (row 1, col 0)
    addq    %rax, %r15         # r15 = B + 8n  (row 1, col 0)
    movq    %r12, %rbx         # rbx = n-2 (row counter)

.row_loop_1:
    # Set up per-row column pointers
    movq    %r9, %rax
    shlq    $3, %rax           # rax = 8n
    leaq    8(%r14), %rsi      # rsi = src_row + 8     (col 1 of current row)
    movq    %r14, %rdi
    subq    %rax, %rdi         # rdi = src_row - 8n
    addq    $8, %rdi           # rdi = src_row_up + 8  (col 1 of row above)
    leaq    (%r14, %rax), %r10 # r10 = src_row + 8n
    addq    $8, %r10           # r10 = src_row_down + 8 (col 1 of row below)
    leaq    8(%r15), %r11      # r11 = dst_row + 8     (col 1 of destination)

    # Vector inner loop: process 2 columns per iteration
    movq    %r13, %rax
    testq   %rax, %rax
    jz      .scalar_rem_1

.col_vec_1:
    vmovupd (%rsi), %xmm0      # center:  src[i][j],   src[i][j+1]
    vmovupd (%rdi), %xmm1      # up:      src[i-1][j], src[i-1][j+1]
    vmovupd (%r10), %xmm2      # down:    src[i+1][j], src[i+1][j+1]
    vmovupd -8(%rsi), %xmm3    # left:    src[i][j-1], src[i][j]
    vmovupd 8(%rsi), %xmm4     # right:   src[i][j+1], src[i][j+2]
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    addq    $16, %rsi
    addq    $16, %rdi
    addq    $16, %r10
    addq    $16, %r11
    decq    %rax
    jnz     .col_vec_1

.scalar_rem_1:
    # Handle the odd tail element (when n-2 is odd)
    testq   $1, %r12
    jz      .row_end_1
    movsd   (%rsi), %xmm0
    addsd   (%rdi), %xmm0
    addsd   (%r10), %xmm0
    addsd   -8(%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r11)

.row_end_1:
    # Advance to next row
    movq    %r9, %rax
    shlq    $3, %rax
    addq    %rax, %r14
    addq    %rax, %r15
    decq    %rbx
    jnz     .row_loop_1

    # ---- Phase 2: A = f(B)  (src = B, dst = A) ----
    movq    %rcx, %r14         # r14 = src base
    movq    %rdx, %r15         # r15 = dst base
    movq    %r9, %rax
    shlq    $3, %rax
    addq    %rax, %r14         # r14 = B + 8n
    addq    %rax, %r15         # r15 = A + 8n
    movq    %r12, %rbx

.row_loop_2:
    movq    %r9, %rax
    shlq    $3, %rax
    leaq    8(%r14), %rsi
    movq    %r14, %rdi
    subq    %rax, %rdi
    addq    $8, %rdi
    leaq    (%r14, %rax), %r10
    addq    $8, %r10
    leaq    8(%r15), %r11

    movq    %r13, %rax
    testq   %rax, %rax
    jz      .scalar_rem_2

.col_vec_2:
    vmovupd (%rsi), %xmm0
    vmovupd (%rdi), %xmm1
    vmovupd (%r10), %xmm2
    vmovupd -8(%rsi), %xmm3
    vmovupd 8(%rsi), %xmm4
    vaddpd  %xmm1, %xmm0, %xmm0
    vaddpd  %xmm2, %xmm0, %xmm0
    vaddpd  %xmm3, %xmm0, %xmm0
    vaddpd  %xmm4, %xmm0, %xmm0
    vmulpd  %xmm15, %xmm0, %xmm0
    vmovupd %xmm0, (%r11)
    addq    $16, %rsi
    addq    $16, %rdi
    addq    $16, %r10
    addq    $16, %r11
    decq    %rax
    jnz     .col_vec_2

.scalar_rem_2:
    testq   $1, %r12
    jz      .row_end_2
    movsd   (%rsi), %xmm0
    addsd   (%rdi), %xmm0
    addsd   (%r10), %xmm0
    addsd   -8(%rsi), %xmm0
    addsd   8(%rsi), %xmm0
    mulsd   .LC0(%rip), %xmm0
    movsd   %xmm0, (%r11)

.row_end_2:
    movq    %r9, %rax
    shlq    $3, %rax
    addq    %rax, %r14
    addq    %rax, %r15
    decq    %rbx
    jnz     .row_loop_2

    # Decrement timestep counter
    decq    %r8
    jnz     .tsteps_loop

    # Epilogue
    vzeroupper
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
