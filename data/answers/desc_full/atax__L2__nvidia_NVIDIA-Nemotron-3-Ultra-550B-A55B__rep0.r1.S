.section .text
.globl atax
.type atax, @function
atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # Stack is 16-byte aligned here (5 pushes = 40 bytes, entry RSP%16=8 -> 8+40=48%16=0)

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # m
    movq    %rsi, %r13          # n
    movq    %rdx, %r14          # A
    movq    %rcx, %r15          # x
    # y is in %r8, tmp is in %r9

    # Compute row_stride = n * 8 (bytes)
    movq    %r13, %r10
    shlq    $3, %r10            # %r10 = row_stride

    # Compute n_vec = largest multiple of 4 <= n
    movq    %r13, %rcx
    andq    $-4, %rcx           # %rcx = n_vec

    # ---------------------------------------------------------
    # Step 1: tmp = A * x  (tmp length m)
    # ---------------------------------------------------------
    movq    %r14, %rdi          # row_ptr = A
    xorq    %rax, %rax          # i = 0

.Louter1:
    cmpq    %r12, %rax
    jge     .Lend_outer1

    vxorpd  %ymm0, %ymm0, %ymm0 # acc = 0
    xorq    %rbx, %rbx          # j = 0

.Linner1_vec:
    cmpq    %rcx, %rbx
    jge     .Lend_inner1_vec

    vmovupd (%rdi, %rbx, 8), %ymm1     # Load 4 doubles from A row
    vmovupd (%r15, %rbx, 8), %ymm2     # Load 4 doubles from x
    vmulpd  %ymm1, %ymm2, %ymm3        # Multiply
    vaddpd  %ymm3, %ymm0, %ymm0        # Accumulate
    addq    $4, %rbx
    jmp     .Linner1_vec

.Lend_inner1_vec:
    # Horizontal sum of ymm0 -> xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0        # xmm0[0] = sum of 4 elements

    # Scalar remainder loop for n % 4 != 0
    cmpq    %r13, %rbx
    jge     .Lstore_tmp1

    movq    %rbx, %rdx
.Lscalar1:
    cmpq    %r13, %rdx
    jge     .Lstore_tmp1
    vmovsd  (%rdi, %rdx, 8), %xmm1     # Load A[i, j]
    vmovsd  (%r15, %rdx, 8), %xmm3     # Load x[j]
    vmulsd  %xmm3, %xmm1, %xmm1        # xmm1 = A * x (src1 must be register)
    vaddsd  %xmm1, %xmm0, %xmm0
    incq    %rdx
    jmp     .Lscalar1

.Lstore_tmp1:
    vmovsd  %xmm0, (%r9, %rax, 8)     # tmp[i] = sum

    addq    %r10, %rdi                # row_ptr += row_stride
    incq    %rax
    jmp     .Louter1

.Lend_outer1:

    # ---------------------------------------------------------
    # Step 2: y = A^T * tmp  (y length n)
    # Initialize y to 0
    # ---------------------------------------------------------
    vxorpd  %ymm0, %ymm0, %ymm0
    xorq    %rax, %rax

.Linit_y_vec:
    cmpq    %rcx, %rax
    jge     .Lend_init_y_vec
    vmovupd %ymm0, (%r8, %rax, 8)
    addq    $4, %rax
    jmp     .Linit_y_vec

.Lend_init_y_vec:
    cmpq    %r13, %rax
    jge     .Lend_init_y
    movq    %rax, %rdx
.Lscalar_init_y:
    cmpq    %r13, %rdx
    jge     .Lend_init_y
    vmovq   %xmm0, (%r8, %rdx, 8)
    incq    %rdx
    jmp     .Lscalar_init_y

.Lend_init_y:

    # Main loop: for each row i, y += tmp[i] * A[i,:]
    movq    %r14, %rdi          # row_ptr = A
    xorq    %rax, %rax          # i = 0

.Louter2:
    cmpq    %r12, %rax
    jge     .Lend_outer2

    vmovsd  (%r9, %rax, 8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # Broadcast tmp[i] to 4 lanes

    xorq    %rbx, %rbx          # j = 0

.Linner2_vec:
    cmpq    %rcx, %rbx
    jge     .Lend_inner2_vec

    vmovupd (%r8, %rbx, 8), %ymm2    # Load y chunk
    vmovupd (%rdi, %rbx, 8), %ymm3   # Load A row chunk
    vmulpd  %ymm1, %ymm3, %ymm4      # tmp[i] * A_row
    vaddpd  %ymm4, %ymm2, %ymm2      # y +=
    vmovupd %ymm2, (%r8, %rbx, 8)    # Store y chunk
    addq    $4, %rbx
    jmp     .Linner2_vec

.Lend_inner2_vec:
    cmpq    %r13, %rbx
    jge     .Lnext_row2

    movq    %rbx, %rdx
.Lscalar2:
    cmpq    %r13, %rdx
    jge     .Lnext_row2
    vmovsd  (%r8, %rdx, 8), %xmm2    # Load y[j]
    vmovsd  (%rdi, %rdx, 8), %xmm3   # Load A[i, j]
    vmulsd  %xmm1, %xmm3, %xmm3      # xmm3 = tmp[i] * A[i, j] (src1 is register)
    vaddsd  %xmm3, %xmm2, %xmm2      # y[j] +=
    vmovsd  %xmm2, (%r8, %rdx, 8)    # Store y[j]
    incq    %rdx
    jmp     .Lscalar2

.Lnext_row2:
    addq    %r10, %rdi
    incq    %rax
    jmp     .Louter2

.Lend_outer2:

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size atax, .-atax
