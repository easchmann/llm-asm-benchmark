    .text
    .globl syrk
syrk:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Move arguments to stable registers
    movq    %rdi, %r12     # n
    movq    %rsi, %r13     # m
    movq    %rdx, %r14     # C
    movq    %rcx, %r15     # A
    vmovapd %xmm0, %xmm12  # alpha
    vmovapd %xmm1, %xmm13  # beta

    # rcx = m * 8 (byte offset for advancing A_j)
    movq    %r13, %rcx
    shlq    $3, %rcx

    # i = 0
    xorq    %rbx, %rbx

.Louter_i:
    cmpq    %r12, %rbx
    jge     .Ldone

    # r8 = A + i*m
    movq    %rbx, %rax
    imulq   %r13, %rax
    leaq    (%r15,%rax,8), %r8

    # r9 = C + i*n
    movq    %rbx, %rax
    imulq   %r12, %rax
    leaq    (%r14,%rax,8), %r9

    # inner loop setup: j = 0, A_j = A, C_ij = C_i
    movq    %r15, %r10     # A_j
    movq    %r9, %r11      # C_ij
    movq    %rbx, %rax
    incq    %rax           # rax = i+1
    xorq    %rbp, %rbp     # j = 0

.Linner_j:
    cmpq    %rax, %rbp
    jge     .Lnext_i

    # ---- compute dot product of row i and row j ----
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0
    xorq    %rsi, %rsi             # k = 0
    movq    %r13, %rdx
    subq    $4, %rdx               # rdx = m-4
    testq   %rdx, %rdx
    js      .Ldot_tail             # if m < 4, skip vector loop

.Ldot_loop4:
    vmovupd (%r8,%rsi,8), %ymm1
    vmovupd (%r10,%rsi,8), %ymm2
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rsi
    cmpq    %rsi, %rdx
    jge     .Ldot_loop4

    # reduce vector accumulator to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    jmp     .Ldot_tail_check

.Ldot_tail:
    # m < 4: reduce zero vector
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0

.Ldot_tail_check:
    # handle leftover elements (0..3)
    cmpq    %r13, %rsi
    jge     .Ldot_done
.Ldot_tail_loop:
    vmovsd  (%r8,%rsi,8), %xmm1
    vmovsd  (%r10,%rsi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rsi
    cmpq    %r13, %rsi
    jl      .Ldot_tail_loop
.Ldot_done:
    # xmm0 = dot product

    # C[i][j] = alpha * dot + beta * C[i][j]
    vmulsd  %xmm12, %xmm0, %xmm0
    vmovsd  (%r11), %xmm1
    vmulsd  %xmm13, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11)

    # advance pointers
    addq    %rcx, %r10      # A_j += m*8
    addq    $8, %r11        # C_ij += 8

    incq    %rbp            # j++
    jmp     .Linner_j

.Lnext_i:
    incq    %rbx            # i++
    jmp     .Louter_i

.Ldone:
    vzeroupper
    # restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
