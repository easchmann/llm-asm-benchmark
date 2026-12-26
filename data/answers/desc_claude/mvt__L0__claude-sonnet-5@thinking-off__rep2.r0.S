.text
.globl mvt
.type mvt, @function

# void mvt(long n, double *x1, double *x2, const double *y_1, const double *y_2, const double *A)
# rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A

mvt:
    test    %rdi, %rdi
    jle     .Ldone

    # Save needed args
    movq    %rdi, %r10      # n
    movq    %rsi, %r11      # x1
    movq    %rdx, %r12      # x2
    movq    %rcx, %r13      # y_1
    movq    %r8,  %r14      # y_2
    movq    %r9,  %r15      # A

    # ---- First loop: x1[i] += sum_j A[i*n+j] * y_1[j] ----
    xorq    %rax, %rax      # i = 0
.Lloop1_i:
    cmpq    %r10, %rax
    jge     .Lloop1_done

    movq    %rax, %rcx
    imulq   %r10, %rcx      # i*n
    leaq    (%r15,%rcx,8), %rsi  # A + i*n  (row pointer)

    vxorpd  %ymm0, %ymm0, %ymm0  # accumulator vector
    xorq    %rdx, %rdx      # j = 0

    movq    %r10, %r8
    andq    $-4, %r8        # n rounded down to multiple of 4

.Lloop1_j_vec:
    cmpq    %r8, %rdx
    jge     .Lloop1_j_tail_prep

    vmovupd (%rsi,%rdx,8), %ymm1
    vmovupd (%r13,%rdx,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0

    addq    $4, %rdx
    jmp     .Lloop1_j_vec

.Lloop1_j_tail_prep:
    # horizontal sum of ymm0 into xmm0 scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, %xmm0, %xmm0

    # scalar tail
.Lloop1_j_tail:
    cmpq    %r10, %rdx
    jge     .Lloop1_j_end

    vmovsd  (%rsi,%rdx,8), %xmm1
    vmovsd  (%r13,%rdx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    incq    %rdx
    jmp     .Lloop1_j_tail

.Lloop1_j_end:
    # x1[i] += xmm0
    vmovsd  (%r11,%rax,8), %xmm3
    vaddsd  %xmm0, %xmm3, %xmm3
    vmovsd  %xmm3, (%r11,%rax,8)

    incq    %rax
    jmp     .Lloop1_i

.Lloop1_done:

    # ---- Second loop: x2[i] += sum_j A[j*n+i] * y_2[j] ----
    # Strategy: for each j, broadcast y_2[j], and for a vector of i's,
    # x2[i] += A[j*n + i] * y_2[j]
    # We'll accumulate into x2 directly in memory using vectorized loads/stores over i,
    # looping j outer, i inner (strided access on A but contiguous on x2).

    xorq    %rdx, %rdx      # j = 0
.Lloop2_j:
    cmpq    %r10, %rdx
    jge     .Lloop2_done

    movq    %rdx, %rcx
    imulq   %r10, %rcx      # j*n
    leaq    (%r15,%rcx,8), %r9   # A + j*n  (row pointer, contiguous in i)

    vmovsd  (%r14,%rdx,8), %xmm4     # y_2[j]
    vbroadcastsd %xmm4, %ymm4        # broadcast to all lanes

    xorq    %rax, %rax      # i = 0
    movq    %r10, %r8
    andq    $-4, %r8

.Lloop2_i_vec:
    cmpq    %r8, %rax
    jge     .Lloop2_i_tail

    vmovupd (%r9,%rax,8), %ymm1      # A[j*n+i .. i+3]
    vmulpd  %ymm1, %ymm4, %ymm1
    vmovupd (%r12,%rax,8), %ymm2     # x2[i..i+3]
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r12,%rax,8)

    addq    $4, %rax
    jmp     .Lloop2_i_vec

.Lloop2_i_tail:
    cmpq    %r10, %rax
    jge     .Lloop2_i_end

    vmovsd  (%r9,%rax,8), %xmm1
    vmulsd  %xmm4, %xmm1, %xmm1
    vmovsd  (%r12,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%r12,%rax,8)

    incq    %rax
    jmp     .Lloop2_i_tail

.Lloop2_i_end:
    incq    %rdx
    jmp     .Lloop2_j

.Lloop2_done:

.Ldone:
    ret

.size mvt, .-mvt
