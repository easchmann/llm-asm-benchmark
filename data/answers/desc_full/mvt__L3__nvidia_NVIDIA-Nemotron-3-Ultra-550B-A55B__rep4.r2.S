.section .text
.globl mvt
.type mvt, @function
mvt:
    # Prologue: save rbp, allocate stack for n8
    pushq   %rbp
    subq    $8, %rsp

    # rdi = n, rsi = x1, rdx = x2, rcx = y_1, r8 = y_2, r9 = A
    # Compute n8 = n * 8 and store on stack
    leaq    (,%rdi,8), %r10          # %r10 = n * 8
    movq    %r10, (%rsp)             # save n8

    # Initialize row pointer to A
    movq    %r9, %rbp                # %rbp = A_row

    # Outer loop over i (rows)
    xorq    %rax, %rax               # i = 0

.Loop_i:
    cmpq    %rdi, %rax
    jge     .End_i

    # Load y_2[i] and broadcast to YMM0
    vmovsd  (%r8,%rax,8), %xmm0
    vbroadcastsd %xmm0, %ymm0

    # Zero accumulators
    vxorpd  %ymm1, %ymm1, %ymm1      # x1 accumulator (vector)
    vxorpd  %xmm5, %xmm5, %xmm5      # x1 accumulator (scalar remainder)

    # Inner loop over j (columns)
    xorq    %r11, %r11               # j = 0

.Loop_j:
    cmpq    %rdi, %r11
    jge     .End_j

    # Check if at least 4 elements remain
    leaq    4(%r11), %r10
    cmpq    %rdi, %r10
    jg      .Scalar_j

    # Vectorized body (4 doubles)
    vmovupd (%rbp,%r11,8), %ymm2     # load A[i*n + j : j+4]
    vmovupd (%rcx,%r11,8), %ymm3     # load y_1[j : j+4]
    vmulpd  %ymm2, %ymm3, %ymm3      # A * y_1
    vaddpd  %ymm3, %ymm1, %ymm1      # x1_acc += A * y_1

    vmovupd (%rdx,%r11,8), %ymm4     # load x2[j : j+4]
    vmulpd  %ymm2, %ymm0, %ymm3      # A * y_2[i] (reuse ymm3)
    vaddpd  %ymm3, %ymm4, %ymm4      # x2_chunk += A * y_2[i]
    vmovupd %ymm4, (%rdx,%r11,8)     # store x2[j : j+4]

    addq    $4, %r11
    jmp     .Loop_j

.Scalar_j:
    # Scalar body (1 double)
    vmovsd  (%rbp,%r11,8), %xmm2     # A_ij
    vmovsd  (%rcx,%r11,8), %xmm3     # y_1_j
    vmulsd  %xmm2, %xmm3, %xmm3      # A_ij * y_1_j
    vaddsd  %xmm3, %xmm5, %xmm5      # accumulate in scalar

    vmovsd  (%rdx,%r11,8), %xmm4     # x2_j
    vmulsd  %xmm0, %xmm2, %xmm2      # A_ij * y_2[i] (xmm0 holds y_2[i])
    vaddsd  %xmm2, %xmm4, %xmm4      # x2_j += ...
    vmovsd  %xmm4, (%rdx,%r11,8)     # store x2_j

    incq    %r11
    jmp     .Loop_j

.End_j:
    # Add scalar remainder to vector accumulator (low lane)
    vaddsd  %xmm5, %xmm1, %xmm1

    # Horizontal sum of ymm1 (4 doubles)
    vextractf128 $1, %ymm1, %xmm2
    vaddpd  %xmm2, %xmm1, %xmm1
    vhaddpd %xmm1, %xmm1, %xmm1      # now xmm1[0] = sum of all 4 lanes

    # Add to x1[i]
    vmovsd  (%rsi,%rax,8), %xmm2
    vaddsd  %xmm1, %xmm2, %xmm2
    vmovsd  %xmm2, (%rsi,%rax,8)

    # Next row
    incq    %rax
    addq    (%rsp), %rbp             # A_row += n8
    jmp     .Loop_i

.End_i:
    # Epilogue
    addq    $8, %rsp
    popq    %rbp
    ret

.size mvt, .-mvt
