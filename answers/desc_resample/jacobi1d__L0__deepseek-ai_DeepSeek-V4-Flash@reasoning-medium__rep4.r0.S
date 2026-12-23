.file "jacobi1d.s"
.text
.globl jacobi1d
.type jacobi1d, @function

# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B

jacobi1d:
    pushq  %r12
    pushq  %r13
    pushq  %r14
    pushq  %r15

    movq   %rdi, %r12          # tsteps
    movq   %rsi, %r13          # n
    movq   %rdx, %r14          # A
    movq   %rcx, %r15          # B

    # Broadcast constant 3.0 into ymm0 (used for division)
    vbroadcastsd .L_three(%rip), %ymm0

.L_tloop:
    # ----- Phase 1: compute B[1..n-2] from A -----
    movq   $1, %r8             # i = 1
    leaq   (%r14), %r9         # r9 = &A[i-1] = &A[0]
    leaq   8(%r15), %r10       # r10 = &B[i]  = &B[1]
    movq   %r13, %r11
    subq   $5, %r11            # r11 = n - 5 (last vector start)
.L_b_vec_loop:
    cmpq   %r11, %r8
    jg     .L_b_vec_done
    # Load three overlapping vectors: A[i-1..i+2], A[i..i+3], A[i+1..i+4]
    vmovupd (%r9), %ymm1
    vmovupd 8(%r9), %ymm2
    vmovupd 16(%r9), %ymm3
    vaddpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vdivpd  %ymm0, %ymm4, %ymm4   # divide by 3.0
    vmovupd %ymm4, (%r10)         # store B[i..i+3]
    addq    $4, %r8
    addq    $32, %r9
    addq    $32, %r10
    jmp     .L_b_vec_loop
.L_b_vec_done:

    # Scalar remainder for B phase
    movq   %r13, %r11
    subq   $1, %r11             # r11 = n-1 (condition i < n-1)
.L_b_scalar_loop:
    cmpq   %r11, %r8
    jge    .L_b_scalar_done
    movsd  (%r9), %xmm0         # A[i-1]
    movsd  8(%r9), %xmm1        # A[i]
    movsd  16(%r9), %xmm2       # A[i+1]
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    divsd  .L_three(%rip), %xmm0
    movsd  %xmm0, (%r10)        # B[i]
    incq   %r8
    addq   $8, %r9
    addq   $8, %r10
    jmp    .L_b_scalar_loop
.L_b_scalar_done:

    # ----- Phase 2: compute A[1..n-2] from B -----
    movq   $1, %r8              # i = 1
    leaq   (%r15), %r9          # r9 = &B[i-1] = &B[0]
    leaq   8(%r14), %r10        # r10 = &A[i]  = &A[1]
    movq   %r13, %r11
    subq   $5, %r11             # r11 = n-5
.L_a_vec_loop:
    cmpq   %r11, %r8
    jg     .L_a_vec_done
    vmovupd (%r9), %ymm1        # B[i-1..i+2]
    vmovupd 8(%r9), %ymm2       # B[i..i+3]
    vmovupd 16(%r9), %ymm3      # B[i+1..i+4]
    vaddpd  %ymm2, %ymm1, %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vdivpd  %ymm0, %ymm4, %ymm4
    vmovupd %ymm4, (%r10)       # store A[i..i+3]
    addq    $4, %r8
    addq    $32, %r9
    addq    $32, %r10
    jmp     .L_a_vec_loop
.L_a_vec_done:

    # Scalar remainder for A phase
    movq   %r13, %r11
    subq   $1, %r11             # r11 = n-1
.L_a_scalar_loop:
    cmpq   %r11, %r8
    jge    .L_a_scalar_done
    movsd  (%r9), %xmm0         # B[i-1]
    movsd  8(%r9), %xmm1        # B[i]
    movsd  16(%r9), %xmm2       # B[i+1]
    addsd  %xmm1, %xmm0
    addsd  %xmm2, %xmm0
    divsd  .L_three(%rip), %xmm0
    movsd  %xmm0, (%r10)        # A[i]
    incq   %r8
    addq   $8, %r9
    addq   $8, %r10
    jmp    .L_a_scalar_loop
.L_a_scalar_done:

    decq   %r12
    jnz    .L_tloop

    popq   %r15
    popq   %r14
    popq   %r13
    popq   %r12
    ret

.section .rodata
.align 8
.L_three:
    .double 3.0
.size jacobi1d, .-jacobi1d
.section .note.GNU-stack,"",@progbits
