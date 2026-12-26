.section .rodata
.align 8
const_0_2:
    .double 0.2

.section .text
.globl jacobi2d
.type jacobi2d, @function
jacobi2d:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Register assignment:
    # %rdi = tsteps
    # %rsi = n
    # %rdx = src (A initially)
    # %rcx = dst (B initially)
    # %r8  = i (row index)
    # %r9  = offset_i (i * row_stride)
    # %r10 = row_stride (n*8)
    # %r11 = n_minus_2 (n-2)
    # %r12 = n_minus_5 (n-5)
    # %r13 = src_row_i base pointer
    # %r14 = src_row_im1 base pointer
    # %r15 = src_row_ip1 base pointer
    # %rbx = dst_row_i base pointer
    # %rbp = pass counter (2)
    # %rax = j (column index)

    # Compute constants
    movq    %rsi, %rax
    shlq    $3, %rax            # %rax = n*8
    movq    %rax, %r10          # row_stride
    leaq    -2(%rsi), %r11      # n-2
    leaq    -5(%rsi), %r12      # n-5

    # Load 0.2 into %ymm15
    vmovsd  const_0_2(%rip), %xmm0
    vbroadcastsd %xmm0, %ymm15

    # Outer loop over tsteps
    testq   %rdi, %rdi
    jle     .done

.outer_loop:
    movq    $2, %rbp            # two passes per tstep

.pass_loop:
    # Initialize row loop
    movq    $1, %r8             # i = 1
    movq    %r10, %r9           # offset_i = row_stride (i=1)

.row_loop:
    cmpq    %r11, %r8
    jg      .row_loop_end

    # Compute row base pointers
    leaq    (%rdx,%r9), %r13            # src_row_i
    leaq    (%rdx,%r9), %rax
    subq    %r10, %rax
    movq    %rax, %r14                  # src_row_im1
    leaq    (%rdx,%r9), %rax
    addq    %r10, %rax
    movq    %rax, %r15                  # src_row_ip1
    leaq    (%rcx,%r9), %rbx            # dst_row_i

    # Vectorized inner loop (process 4 doubles per iteration)
    movq    $1, %rax            # j = 1

.vec_loop:
    cmpq    %r12, %rax
    jg      .vec_loop_end

    # Load center, left, right, up, down
    vmovupd (%r13,%rax,8), %ymm0          # center
    vmovupd -8(%r13,%rax,8), %ymm1        # left
    vmovupd 8(%r13,%rax,8), %ymm2         # right
    vmovupd (%r14,%rax,8), %ymm3          # up
    vmovupd (%r15,%rax,8), %ymm4          # down

    # Sum = center + left + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm15, %ymm0, %ymm0

    # Store result
    vmovupd %ymm0, (%rbx,%rax,8)

    addq    $4, %rax
    jmp     .vec_loop

.vec_loop_end:
    # Scalar cleanup for remaining columns
    cmpq    %r11, %rax
    jg      .row_loop_next

.scalar_loop:
    vmovsd  (%r13,%rax,8), %xmm0          # center
    vmovsd  -8(%r13,%rax,8), %xmm1        # left
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  8(%r13,%rax,8), %xmm1         # right
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r14,%rax,8), %xmm1          # up
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  (%r15,%rax,8), %xmm1          # down
    vaddsd  %xmm1, %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0          # multiply by 0.2
    vmovsd  %xmm0, (%rbx,%rax,8)          # store

    incq    %rax
    cmpq    %r11, %rax
    jle     .scalar_loop

.row_loop_next:
    incq    %r8
    addq    %r10, %r9
    jmp     .row_loop

.row_loop_end:
    # Swap src and dst for next pass
    xchgq   %rdx, %rcx
    decq    %rbp
    jnz     .pass_loop

    decq    %rdi
    jnz     .outer_loop

.done:
    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
