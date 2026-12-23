# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
#
# rdi = n
# rsi = x1
# rdx = x2
# rcx = y_1
# r8  = y_2
# r9  = A
#
# System V AMD64 ABI, AT&T syntax.

    .text
    .globl mvt
    .type mvt, @function
mvt:
    testq   %rdi, %rdi
    jle     .Ldone

    # Save args into registers that survive across loops
    # n -> r10
    movq    %rdi, %r10
    # x1 -> r11
    movq    %rsi, %r11
    # x2 -> r12 (need to push since callee-saved)
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbx
    pushq   %rbp

    movq    %rdx, %r12      # x2
    movq    %rcx, %r13      # y_1
    movq    %r8,  %r14      # y_2
    movq    %r9,  %r15      # A

    # ---------- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----------
    xorq    %rbx, %rbx      # i = 0
.Lrow_loop:
    cmpq    %r10, %rbx
    jge     .Lrow_done

    movq    %rbx, %rax
    imulq   %r10, %rax      # i*n
    leaq    (%r15,%rax,8), %rbp   # &A[i*n]

    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rcx, %rcx      # j = 0

    movq    %r10, %rdx
    andq    $-4, %rdx       # n rounded down to multiple of 4

.Lcol_vec:
    cmpq    %rdx, %rcx
    jge     .Lcol_vec_done
    vmovupd (%rbp,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rcx
    jmp     .Lcol_vec

.Lcol_vec_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

.Lcol_scalar:
    cmpq    %r10, %rcx
    jge     .Lcol_scalar_done
    vmovsd  (%rbp,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm0
    incq    %rcx
    jmp     .Lcol_scalar

.Lcol_scalar_done:
    vmovsd  (%r11,%rbx,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rbx,8)

    incq    %rbx
    jmp     .Lrow_loop

.Lrow_done:

    # ---------- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----------
    # Strategy: for each row j, add A[j*n+i]*y_2[j] to accumulator x2[i] for all i.
    # This avoids strided loads: iterate i contiguous for vectorization.

    # First load x2 into... we will update x2 array in place by iterating:
    # for j in 0..n: scale = y_2[j]; x2[i] += A[j*n+i]*scale  for all i (vectorized over i)

    xorq    %rbx, %rbx      # j = 0
.Lcolsum_row:
    cmpq    %r10, %rbx
    jge     .Lcolsum_done

    vmovsd  (%r14,%rbx,8), %xmm4   # y_2[j]
    vmovddup %xmm4, %xmm4
    vinsertf128 $1, %xmm4, %ymm4, %ymm4   # broadcast scale into ymm4

    movq    %rbx, %rax
    imulq   %r10, %rax
    leaq    (%r15,%rax,8), %rbp    # &A[j*n]

    xorq    %rcx, %rcx             # i = 0
    movq    %r10, %rdx
    andq    $-4, %rdx

.Linner_vec:
    cmpq    %rdx, %rcx
    jge     .Linner_vec_done
    vmovupd (%r12,%rcx,8), %ymm0        # x2[i..i+3]
    vmovupd (%rbp,%rcx,8), %ymm1        # A[j*n+i..i+3]
    vfmadd231pd %ymm1, %ymm4, %ymm0
    vmovupd %ymm0, (%r12,%rcx,8)
    addq    $4, %rcx
    jmp     .Linner_vec

.Linner_vec_done:
    vmovsd  %xmm4, %xmm4, %xmm5         # scalar scale (low 64 bits same)

.Linner_scalar:
    cmpq    %r10, %rcx
    jge     .Linner_scalar_done
    vmovsd  (%r12,%rcx,8), %xmm0
    vmovsd  (%rbp,%rcx,8), %xmm1
    vfmadd231sd %xmm1, %xmm5, %xmm0
    vmovsd  %xmm0, (%r12,%rcx,8)
    incq    %rcx
    jmp     .Linner_scalar

.Linner_scalar_done:
    incq    %rbx
    jmp     .Lcolsum_row

.Lcolsum_done:

    popq    %rbp
    popq    %rbx
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12

.Ldone:
    ret
    .size mvt, .-mvt
