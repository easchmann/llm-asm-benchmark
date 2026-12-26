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

    # Arguments: rdi=tsteps, rsi=n, rdx=A, rcx=B
    movq    %rdi, %r15            # r15 = tsteps
    movq    %rsi, %rbx            # rbx = n
    movq    %rdx, %r12            # r12 = A base pointer
    movq    %rcx, %r13            # r13 = B base pointer

    # Compute row stride in bytes: n * 8
    movq    %rbx, %r8
    shlq    $3, %r8               # r8 = row_stride = n*8

    # Interior columns = n - 2
    movq    %rbx, %r10
    subq    $2, %r10              # r10 = interior_cols
    # Vector iterations (4 doubles per ymm)
    movq    %r10, %rax
    shrq    $2, %rax              # rax = vec_iter = interior_cols / 4
    movq    %rax, %r10            # r10 = vec_iter (will be reused per row)
    # Remainder columns
    movq    %r10, %rax
    shlq    $2, %rax              # rax = vec_iter * 4
    subq    %rax, %r10            # r10 = rem = interior_cols % 4
    movq    %r10, %rbp            # rbp = rem (callee-saved)

    # Broadcast 0.2 to ymm14
    movabsq $0x3FC999999999999A, %rax   # double 0.2
    vmovq   %rax, %xmm14
    vbroadcastsd %xmm14, %ymm14

    # Outer time-step loop
.L_tsteps_loop:
    # Two passes per time step: pass 0 (A->B), pass 1 (B->A)
    movq    $2, %r11              # r11 = pass counter

.L_pass_loop:
    # Set up row pointers for current input (r12) and output (r13)
    # i=1: input_row = r12 + row_stride, input_row_prev = r12, input_row_next = r12 + 2*row_stride
    # output_row = r13 + row_stride
    movq    %r12, %rsi
    addq    %r8, %rsi             # rsi = input_row (current)
    movq    %r12, %rdi            # rdi = input_row_prev
    leaq    (%r12,%r8,2), %rdx    # rdx = input_row_next
    movq    %r13, %rcx
    addq    %r8, %rcx             # rcx = output_row

    # Row counter: interior rows = n-2
    movq    %rbx, %r9
    subq    $2, %r9               # r9 = row counter

.L_row_loop:
    # Vectorized column loop (process 4 doubles per iteration)
    # rax = byte offset from row start (start at 8 for j=1, increment by 32)
    movq    $8, %rax
    testq   %r10, %r10
    jz      .L_vec_done

.L_vec_loop:
    # Load center, left, right, up, down
    vmovupd (%rsi,%rax), %ymm0           # center
    vmovupd -8(%rsi,%rax), %ymm1         # left
    vmovupd 8(%rsi,%rax), %ymm2          # right
    vmovupd (%rdi,%rax), %ymm3           # up
    vmovupd (%rdx,%rax), %ymm4           # down

    # Sum = center + left + right + up + down
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm0
    vaddpd  %ymm3, %ymm0, %ymm0
    vaddpd  %ymm4, %ymm0, %ymm0

    # Multiply by 0.2
    vmulpd  %ymm14, %ymm0, %ymm0

    # Store to output
    vmovupd %ymm0, (%rcx,%rax)

    # Next vector (offset += 32)
    addq    $32, %rax
    decq    %r10
    jnz     .L_vec_loop

.L_vec_done:
    # Remainder columns (scalar)
    testq   %rbp, %rbp
    jz      .L_rem_done

    # r10 is now 0, we'll use it as remainder index
    movq    %rbp, %r10
.L_rem_loop:
    # Compute address for current column: base + rax (rax holds current byte offset)
    # But rax is at vec_iter*32 + 8. We'll use rax as the base offset for remainder.
    # Load scalars
    vmovsd  (%rsi,%rax), %xmm0           # center
    vmovsd  -8(%rsi,%rax), %xmm1         # left
    vmovsd  8(%rsi,%rax), %xmm2          # right
    vmovsd  (%rdi,%rax), %xmm3           # up
    vmovsd  (%rdx,%rax), %xmm4           # down

    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vaddsd  %xmm4, %xmm0, %xmm0

    vmulsd  %xmm14, %xmm0, %xmm0

    vmovsd  %xmm0, (%rcx,%rax)

    addq    $8, %rax
    decq    %r10
    jnz     .L_rem_loop

.L_rem_done:
    # Advance row pointers by one row (row_stride)
    addq    %r8, %rsi
    addq    %r8, %rdi
    addq    %r8, %rdx
    addq    %r8, %rcx

    decq    %r9
    jnz     .L_row_loop

    # End of pass: swap input and output bases for next pass
    movq    %r12, %rax
    movq    %r13, %r12
    movq    %rax, %r13

    decq    %r11
    jnz     .L_pass_loop

    # End of time step
    decq    %r15
    jnz     .L_tsteps_loop

    # Epilogue: restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size jacobi2d, .-jacobi2d
