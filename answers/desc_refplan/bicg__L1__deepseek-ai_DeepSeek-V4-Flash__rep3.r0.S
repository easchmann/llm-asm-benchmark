    .text
    .globl bicg
    .type bicg, @function

bicg:
    # Load r (7th argument) from stack
    movq    8(%rsp), %r10

    # Save original m for row stride calculation
    movq    %rdi, %r12          # r12 = m

    # Clear s array (m elements)
    xorl    %eax, %eax
    movq    %rdi, %r13          # r13 = m
    # Vector clear part (4 at a time)
    vxorps  %ymm0, %ymm0, %ymm0
    movq    %rdi, %r11
    shrq    $2, %r11
    shlq    $4, %r11            # r11 = m/4 * 16 bytes
    cmpq    $4, %rdi
    jb      .Lclear_scalar
.Lclear_vector:
    vmovups %ymm0, (%rcx,%rax)
    addq    $32, %rax
    cmpq    %rax, %r11
    ja      .Lclear_vector
.Lclear_scalar:
    # Scalar clear for remaining elements
    movq    %r11, %rax
    shrq    $4, %rax
    shlq    $2, %rax            # number of vector-cleared elements
    cmpq    %rax, %r13
    je      .Lclear_done
.Lclear_scalar_loop:
    vmovsd  %xmm0, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rax, %r13
    ja      .Lclear_scalar_loop
.Lclear_done:

    # Initialize row processing
    xorl    %r14d, %r14d        # row index i = 0
    movq    %rdx, %r15          # current row pointer
    movq    %r8, %rbx           # q pointer

.Lrow_loop:
    cmpq    %rsi, %r14
    jge     .Ldone

    # Broadcast r[i] into ymm3
    vbroadcastsd (%r10,%r14,8), %ymm3

    # Clear dot product accumulator
    vxorps  %ymm2, %ymm2, %ymm2

    # Vector part
    movq    %rdi, %r11
    shrq    $2, %r11
    shlq    $4, %r11            # r11 = m/4 * 16 bytes (in bytes)
    xorl    %eax, %eax          # byte offset

    cmpq    $4, %rdi
    jb      .Lscalar_part
.Lvector_loop:
    # Load A[i][j..j+3]
    vmovups (%r15,%rax), %ymm4
    # Load p[j..j+3]
    vmovups (%r9,%rax), %ymm5
    # Accumulate dot product
    vmulpd  %ymm5, %ymm4, %ymm6
    vaddpd  %ymm6, %ymm2, %ymm2
    # Update s[j..j+3] += A[i][j..j+3] * r[i]
    vmulpd  %ymm3, %ymm4, %ymm6
    vmovups (%rcx,%rax), %ymm7
    vaddpd  %ymm6, %ymm7, %ymm7
    vmovups %ymm7, (%rcx,%rax)
    addq    $32, %rax
    cmpq    %rax, %r11
    ja      .Lvector_loop

.Lscalar_part:
    # Reduce ymm2 to scalar
    vhaddpd %ymm2, %ymm2, %ymm2
    vperm2f128 $0x01, %ymm2, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovsd  %xmm2, 0(%rbx)

    # Scalar tail
    movq    %r11, %rax
    shrq    $4, %rax
    shlq    $2, %rax            # number of vector-processed elements
    cmpq    %rax, %rdi
    je      .Lnext_row
.Lscalar_tail_loop:
    # Load A[i][j]
    vmovsd  (%r15,%rax,8), %xmm4
    # Dot product
    vmovsd  (%r9,%rax,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm6
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, 0(%rbx)
    # Update s[j]
    vmulsd  %xmm3, %xmm4, %xmm6
    vmovsd  (%rcx,%rax,8), %xmm7
    vaddsd  %xmm6, %xmm7, %xmm7
    vmovsd  %xmm7, (%rcx,%rax,8)
    incq    %rax
    cmpq    %rax, %rdi
    ja      .Lscalar_tail_loop

.Lnext_row:
    # Advance pointers
    movq    %r12, %rax
    shlq    $3, %rax            # 8*m bytes
    addq    %rax, %r15          # row pointer
    addq    $8, %rbx            # q pointer
    incq    %r14                # row index
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
    .size bicg, .-bicg
