.globl gemver
.text

gemver:
    # Save callee-saved registers
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Load stack arguments
    movq    8(%rsp), %r10    # w
    movq    16(%rsp), %r11   # x
    movq    24(%rsp), %r12   # y
    movq    32(%rsp), %r13   # z

    # Keep n in %rdi, A in %rsi, u1 in %rdx, v1 in %rcx, u2 in %r8, v2 in %r9
    # alpha in %xmm0, beta in %xmm1

    # Save n for later
    movq    %rdi, %rbp       # n

    # Compute n*8 for stride
    movq    %rdi, %rax
    shlq    $3, %rax
    movq    %rax, %r15       # row_stride = n*8

    # Phase 1: A update
    xorq    %r14, %r14       # i = 0
phase1_outer:
    cmpq    %rbp, %r14
    jae     phase1_done

    # Compute row start: A + i*n*8
    movq    %r14, %rax
    imulq   %r15, %rax       # i * n*8
    leaq    (%rsi,%rax), %r9 # row_ptr in %r9 (preserve v2 base in %r9? need to save it)
    
    # Save v2 base pointer since we'll clobber %r9
    movq    %r9, %r13        # save v2 base in %r13 (z is loaded already)
    # Restore z pointer from stack again
    movq    32(%rsp), %r13   # z

    # Load u1[i], u2[i]
    leaq    (%rdx,%r14,8), %rax
    vbroadcastsd (%rax), %ymm8    # u1[i]
    leaq    (%r8,%r14,8), %rax
    vbroadcastsd (%rax), %ymm9    # u2[i]

    # Inner j loop
    xorq    %rbx, %rbx       # j = 0

    # Check if n >= 4
    cmpq    $4, %rbp
    jl      phase1_scalar_tail

phase1_vector_loop:
    # Ensure 4 elements remain
    movq    %rbp, %rax
    subq    %rbx, %rax
    cmpq    $4, %rax
    jl      phase1_scalar_tail

    # j_byte = j*8
    movq    %rbx, %rax
    shlq    $3, %rax

    # v1[j..j+3], v2[j..j+3] - v2 is in %r8
    vmovupd (%rcx,%rax), %ymm10
    vmovupd (%r8,%rax), %ymm11

    # t1 = u1[i] * v1[j]
    vmulpd  %ymm8, %ymm10, %ymm12
    # t2 = u2[i] * v2[j]
    vmulpd  %ymm9, %ymm11, %ymm13
    # sum = t1 + t2
    vaddpd  %ymm12, %ymm13, %ymm14

    # A[i*n+j] += sum
    movq    %r14, %rdi
    imulq   %rbp, %rdi       # i*n
    addq    %rbx, %rdi       # i*n+j
    shlq    $3, %rdi
    vmovupd (%rsi,%rdi), %ymm15
    vaddpd  %ymm14, %ymm15, %ymm15
    vmovupd %ymm15, (%rsi,%rdi)

    addq    $4, %rbx
    jmp     phase1_vector_loop

phase1_scalar_tail:
phase1_scalar_loop:
    cmpq    %rbp, %rbx
    jge     phase1_inner_done

    # Compute index = i*n+j
    movq    %r14, %rax
    imulq   %rbp, %rax
    addq    %rbx, %rax
    shlq    $3, %rax

    # Load v1[j], v2[j]
    leaq    (%rcx,%rbx,8), %rdi
    movsd   (%rdi), %xmm2
    leaq    (%r8,%rbx,8), %rdi
    movsd   (%rdi), %xmm3

    # t1 = u1[i] * v1[j]
    vmovq   %xmm8, %xmm4
    mulsd   %xmm2, %xmm4
    # t2 = u2[i] * v2[j]
    vmovq   %xmm9, %xmm5
    mulsd   %xmm3, %xmm5
    # sum
    addsd   %xmm5, %xmm4

    # A[i*n+j] += sum
    movsd   (%rsi,%rax), %xmm6
    addsd   %xmm4, %xmm6
    movsd   %xmm6, (%rsi,%rax)

    incq    %rbx
    jmp     phase1_scalar_loop

phase1_inner_done:
    incq    %r14
    jmp     phase1_outer

phase1_done:

    # Phase 2: x[i] += beta * sum_j A[j*n+i] * y[j]
    xorq    %r14, %r14       # i = 0
phase2_outer:
    cmpq    %rbp, %r14
    jae     phase2_done

    # x[i] initial
    leaq    (%r11,%r14,8), %rax
    movsd   (%rax), %xmm10

    xorq    %rbx, %rbx       # j = 0
phase2_inner:
    cmpq    %rbp, %rbx
    jge     phase2_inner_done

    # A[j*n + i]
    movq    %rbx, %rax
    imulq   %rbp, %rax
    addq    %r14, %rax
    shlq    $3, %rax
    movsd   (%rsi,%rax), %xmm2

    # y[j]
    leaq    (%r12,%rbx,8), %rax
    movsd   (%rax), %xmm3

    # beta * A * y
    mulsd   %xmm1, %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm10

    incq    %rbx
    jmp     phase2_inner

phase2_inner_done:
    leaq    (%r11,%r14,8), %rax
    movsd   %xmm10, (%rax)

    incq    %r14
    jmp     phase2_outer

phase2_done:

    # Phase 3: x[i] += z[i]
    xorq    %r14, %r14
phase3_loop:
    cmpq    %rbp, %r14
    jae     phase3_done

    leaq    (%r11,%r14,8), %rax
    movsd   (%rax), %xmm2
    leaq    (%r13,%r14,8), %rax
    movsd   (%rax), %xmm3
    addsd   %xmm3, %xmm2
    leaq    (%r11,%r14,8), %rax
    movsd   %xmm2, (%rax)

    incq    %r14
    jmp     phase3_loop

phase3_done:

    # Phase 4: w[i] += alpha * sum_j A[i*n+j] * x[j]
    vbroadcastsd %xmm0, %ymm7

    xorq    %r14, %r14       # i = 0
phase4_outer:
    cmpq    %rbp, %r14
    jae     phase4_done

    # w[i] initial
    leaq    (%r10,%r14,8), %rax
    movsd   (%rax), %xmm10

    # row start = A + i*n*8
    movq    %r14, %rax
    imulq   %r15, %rax
    leaq    (%rsi,%rax), %r9  # row_ptr

    xorq    %rbx, %rbx       # j = 0
phase4_inner:
    cmpq    %rbp, %rbx
    jge     phase4_inner_done

    # A[i*n+j]
    movq    %rbx, %rax
    shlq    $3, %rax
    movsd   (%r9,%rax), %xmm2
    # x[j]
    leaq    (%r11,%rbx,8), %rax
    movsd   (%rax), %xmm3

    # alpha * A * x
    mulsd   %xmm0, %xmm2
    mulsd   %xmm3, %xmm2
    addsd   %xmm2, %xmm10

    incq    %rbx
    jmp     phase4_inner

phase4_inner_done:
    # Store w[i]
    leaq    (%r10,%r14,8), %rax
    movsd   %xmm10, (%rax)

    incq    %r14
    jmp     phase4_outer

phase4_done:

    # Restore registers and return
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret
