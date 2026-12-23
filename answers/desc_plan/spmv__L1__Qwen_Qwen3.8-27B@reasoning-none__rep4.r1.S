.file "spmv.S"
.text
.globl spmv
.type spmv, @function
.align 16
spmv:
    # Prologue
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    pushq   %rbp
    
    # Load y pointer from stack
    # Arguments: rdi=nrows, rsi=ncols, rdx=rowptr, rcx=col, r8=val, r9=x
    # y is at 6*8 = 48(%rsp)
    movq    48(%rsp), %rbx   # rbx = y pointer
    movq    %rdi, %r12       # r12 = nrows (loop counter limit)
    movq    %rdx, %r13       # r13 = rowptr
    movq    %rcx, %r14       # r14 = col
    movq    %r8, %r15        # r15 = val
    # r9 = x (keep in r9)
    xorq    %rax, %rax       # rax = i = 0

    # Check if nrows is 0
    testq   %r12, %r12
    jz      .Ldone

.Lrow_loop:
    # i = rax
    # load rowptr[i] and rowptr[i+1]
    leaq    8(%rax), %rcx     # rcx = i + 1
    movq    (%r13,%rax,8), %rdx   # rdx = rowptr[i] = start
    movq    (%r13,%rcx,8), %r8    # r8 = rowptr[i+1] = end
    
    # count = end - start
    subq    %rdx, %r8        # r8 = count
    
    # if count == 0, y[i] = 0
    testq   %r8, %r8
    je      .Lempty_row

    # Initialize accumulator
    xorps   %xmm0, %xmm0     # acc = 0.0 (xmm0)
    
    # Pointers for inner loop
    # r14 = col base, r15 = val base, r9 = x base
    leaq    (%r14,%rdx,8), %rbp  # rbp = ptr_col = col + start*8
    leaq    (%r15,%rdx,8), %r11  # r11 = ptr_val = val + start*8
    
    # Vector loop: process 4 elements at a time
    # count in %r8
    movq    %r8, %rcx         # save count in rcx for tail calculation later
    shrq    $2, %r8           # r8 = count / 4
    testq   %r8, %r8
    jz      .Ltail_start

.Lvec_loop:
    # Load 4 indices from rbp (ptr_col)
    movdqu  (%rbp), %xmm1     # xmm1 = 4 long indices
    # Load 4 values from r11 (ptr_val)
    movupd  (%r11), %xmm2     # xmm2 = 4 double values
    
    # Gather x values: x[col[k]]
    # vgatherqpd xmm3, [r9 + (xmm1)*8]
    vgatherqpd %xmm1, (%r9), %xmm3
    
    # Multiply val * x_gathered
    vmulpd  %xmm2, %xmm3, %xmm4
    
    # Accumulate
    vaddpd  %xmm4, %xmm0, %xmm0
    
    # Update pointers
    addq    $32, %rbp
    addq    $32, %r11
    
    decq    %r8
    jnz     .Lvec_loop

.Ltail_start:
    # Handle tail: up to 3 elements
    # tail_cnt = count % 4
    andq    $3, %rcx          # rcx = count % 4
    testq   %rcx, %rcx
    jz      .Lreduce_start

.Ltail_loop:
    movq    (%rbp), %r8       # r8 = col index
    movsd   (%r11), %xmm1     # xmm1 = val
    movsd   (%r9,%r8,8), %xmm2 # xmm2 = x[col index]
    vmulpd  %xmm1, %xmm2, %xmm3
    vaddsd  %xmm3, %xmm0, %xmm0
    
    addq    $8, %rbp
    addq    $8, %r11
    decq    %rcx
    jnz     .Ltail_loop

.Lreduce_start:
    # Reduce xmm0 to scalar
    # xmm0: [a0, a1, a2, a3]
    # movhlps xmm1, xmm0 -> [a2, a3, a0, a1]
    movhlps %xmm0, %xmm1
    addpd   %xmm1, %xmm0  # [a0+a2, a1+a3, ...]
    # movhlps xmm1, xmm0 -> [a0+a2, a1+a3, ...] again
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0  # [a0+a1+a2+a3, ...]
    
    # Store y[i]
    movsd   %xmm0, (%rbx,%rax,8)

.Lnext_row:
    incq    %rax
    cmpq    %r12, %rax    # r12 is nrows
    jne     .Lrow_loop

.Ldone:
    vzeroupper
    popq    %rbp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.Lempty_row:
    xorps   %xmm0, %xmm0
    vzeroupper
    movsd   %xmm0, (%rbx,%rax,8)  # y[i] = 0.0
    incq    %rax
    cmpq    %r12, %rax
    jne     .Lrow_loop
    jmp     .Ldone

.size spmv, .-spmv
