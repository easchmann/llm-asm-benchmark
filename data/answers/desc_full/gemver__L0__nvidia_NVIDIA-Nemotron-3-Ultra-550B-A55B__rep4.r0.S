.section .text
.globl gemver
.type gemver, @function
.align 16

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # RBX = n (first argument in RDI)
    movq    %rdi, %rbx

    # Load remaining arguments from stack (after 5 pushes, offsets are +48, +56, +64, +72)
    movq    48(%rsp), %rdi    # w
    movq    56(%rsp), %r10    # x
    movq    64(%rsp), %r11    # y
    movq    72(%rsp), %rax    # z

    # Save alpha and beta in XMM5, XMM6
    movapd  %xmm0, %xmm5      # alpha
    movapd  %xmm1, %xmm6      # beta

    # -------------------------------------------------------------------------
    # Step 1: A += u1*v1^T + u2*v2^T
    # -------------------------------------------------------------------------
    # Registers used in this step:
    #   %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    #   %rdi, %r10, %r11, %rax are free (hold w,x,y,z but not needed here)
    #   %rbx = n, %r12 = i, %r13 = j, %r14 = row_base, %r15 unused
    # Save w,x,y,z to free %rdi, %r10, %r11, %rax for temporaries
    pushq   %rdi
    pushq   %r10
    pushq   %r11
    pushq   %rax

    # Compute n*8 in %rdi, n-4 in %r10
    movq    %rbx, %rdi
    shlq    $3, %rdi          # %rdi = n*8
    movq    %rbx, %r10
    subq    $4, %r10          # %r10 = n-4

    movq    %rsi, %r14        # row_base = A
    xorq    %r12, %r12        # i = 0

.L_step1_outer:
    cmpq    %r12, %rbx
    jge     .L_step1_outer_done

    # Load u1[i] and u2[i], broadcast to YMM0, YMM1
    movsd   (%rdx, %r12, 8), %xmm0
    movsd   (%r8, %r12, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0
    vbroadcastsd %xmm1, %ymm1

    xorq    %r13, %r13        # j = 0

.L_step1_vector:
    cmpq    %r13, %r10
    jg      .L_step1_scalar

    vmovupd (%rcx, %r13, 8), %ymm2      # v1[j:j+3]
    vmovupd (%r9, %r13, 8), %ymm3       # v2[j:j+3]
    vmulpd  %ymm0, %ymm2, %ymm2         # %ymm2 = u1_i * v1
    vmulpd  %ymm1, %ymm3, %ymm3         # %ymm3 = u2_i * v2
    vaddpd  %ymm3, %ymm2, %ymm2         # %ymm2 = u1_i*v1 + u2_i*v2
    vmovupd (%r14, %r13, 8), %ymm3      # load A[i*n + j]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r14, %r13, 8)      # store back

    addq    $4, %r13
    jmp     .L_step1_vector

.L_step1_scalar:
    cmpq    %r13, %rbx
    jge     .L_step1_inner_done

.L_step1_scalar_loop:
    movsd   (%rcx, %r13, 8), %xmm2      # v1[j]
    movsd   (%r9, %r13, 8), %xmm3       # v2[j]
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%r14, %r13, 8), %xmm3      # A[i*n+j]
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r14, %r13, 8)
    incq    %r13
    cmpq    %r13, %rbx
    jl      .L_step1_scalar_loop

.L_step1_inner_done:
    # Increment row_base by n*8
    addq    %rdi, %r14
    incq    %r12
    jmp     .L_step1_outer

.L_step1_outer_done:
    # Restore w,x,y,z
    popq    %rax
    popq    %r11
    popq    %r10
    popq    %rdi

    # -------------------------------------------------------------------------
    # Step 2: x += beta * A^T * y
    # -------------------------------------------------------------------------
    # Registers: %rsi = A, %r10 = x, %r11 = y, %xmm6 = beta
    #            %rbx = n, %r12 = j, %r13 = i, %r14 = row_base, %r15 = n-4
    movq    %rbx, %r15
    subq    $4, %r15          # %r15 = n-4
    movq    %rsi, %r14        # row_base = A
    xorq    %r12, %r12        # j = 0

.L_step2_outer:
    cmpq    %r12, %rbx
    jge     .L_step2_outer_done

    # Load y[j], multiply by beta, broadcast
    movsd   (%r11, %r12, 8), %xmm0
    mulsd   %xmm6, %xmm0
    vbroadcastsd %xmm0, %ymm0

    xorq    %r13, %r13        # i = 0

.L_step2_vector:
    cmpq    %r13, %r15
    jg      .L_step2_scalar

    vmovupd (%r14, %r13, 8), %ymm1      # A[j*n + i]
    vmovupd (%r10, %r13, 8), %ymm2      # x[i]
    vmulpd  %ymm0, %ymm1, %ymm1         # %ymm1 = beta*y_j * A_row
    vaddpd  %ymm1, %ymm2, %ymm2
    vmovupd %ymm2, (%r10, %r13, 8)      # store x[i]

    addq    $4, %r13
    jmp     .L_step2_vector

.L_step2_scalar:
    cmpq    %r13, %rbx
    jge     .L_step2_inner_done

.L_step2_scalar_loop:
    movsd   (%r14, %r13, 8), %xmm1      # A[j*n+i]
    mulsd   %xmm0, %xmm1
    movsd   (%r10, %r13, 8), %xmm2      # x[i]
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%r10, %r13, 8)
    incq    %r13
    cmpq    %r13, %rbx
    jl      .L_step2_scalar_loop

.L_step2_inner_done:
    # row_base += n*8
    leaq    (%r14, %rbx, 8), %r14
    incq    %r12
    jmp     .L_step2_outer

.L_step2_outer_done:

    # -------------------------------------------------------------------------
    # Step 3: x += z
    # -------------------------------------------------------------------------
    # Registers: %r10 = x, %rax = z, %rbx = n, %r12 = i, %r13 = n-4
    movq    %rbx, %r13
    subq    $4, %r13
    xorq    %r12, %r12

.L_step3_vector:
    cmpq    %r12, %r13
    jg      .L_step3_scalar

    vmovupd (%r10, %r12, 8), %ymm0
    vaddpd  (%rax, %r12, 8), %ymm0, %ymm0
    vmovupd %ymm0, (%r10, %r12, 8)

    addq    $4, %r12
    jmp     .L_step3_vector

.L_step3_scalar:
    cmpq    %r12, %rbx
    jge     .L_step3_done

.L_step3_scalar_loop:
    movsd   (%r10, %r12, 8), %xmm0
    addsd   (%rax, %r12, 8), %xmm0
    movsd   %xmm0, (%r10, %r12, 8)
    incq    %r12
    cmpq    %r12, %rbx
    jl      .L_step3_scalar_loop

.L_step3_done:

    # -------------------------------------------------------------------------
    # Step 4: w += alpha * A * x
    # -------------------------------------------------------------------------
    # Registers: %rdi = w, %rsi = A, %r10 = x, %xmm5 = alpha
    #            %rbx = n, %r12 = i, %r13 = j, %r14 = row_base, %r15 = n-4
    movq    %rbx, %r15
    subq    $4, %r15
    movq    %rsi, %r14        # row_base = A
    xorq    %r12, %r12        # i = 0

.L_step4_outer:
    cmpq    %r12, %rbx
    jge     .L_step4_outer_done

    vxorpd  %ymm0, %ymm0, %ymm0   # vector accumulator
    vxorpd  %xmm3, %xmm3, %xmm3   # scalar remainder accumulator

    xorq    %r13, %r13        # j = 0

.L_step4_vector:
    cmpq    %r13, %r15
    jg      .L_step4_scalar

    vmovupd (%r14, %r13, 8), %ymm1      # A[i*n + j]
    vmovupd (%r10, %r13, 8), %ymm2      # x[j]
    vmulpd  %ymm1, %ymm2, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0

    addq    $4, %r13
    jmp     .L_step4_vector

.L_step4_scalar:
    cmpq    %r13, %rbx
    jge     .L_step4_inner_done

.L_step4_scalar_loop:
    movsd   (%r14, %r13, 8), %xmm1
    mulsd   (%r10, %r13, 8), %xmm1
    addsd   %xmm1, %xmm3
    incq    %r13
    cmpq    %r13, %rbx
    jl      .L_step4_scalar_loop

.L_step4_inner_done:
    # Horizontal sum of %ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # %xmm0[0] now holds sum of vector part
    addsd   %xmm3, %xmm0
    mulsd   %xmm5, %xmm0          # multiply by alpha

    # Add to w[i]
    movsd   (%rdi, %r12, 8), %xmm1
    addsd   %xmm0, %xmm1
    movsd   %xmm1, (%rdi, %r12, 8)

    # Next row
    leaq    (%r14, %rbx, 8), %r14
    incq    %r12
    jmp     .L_step4_outer

.L_step4_outer_done:

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
