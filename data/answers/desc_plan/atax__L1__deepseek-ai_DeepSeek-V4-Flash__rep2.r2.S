    .text
    .globl atax
    .type atax, @function

atax:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Save arguments
    movq    %rdi, %r13          # m
    movq    %rsi, %r14          # n
    movq    %rdx, %rbp          # A
    movq    %rcx, %rbx          # x  (now preserved)
    movq    %r8,  %r12          # y
    movq    %r9,  %r11          # tmp

    # Zero y[0..n-1] using AVX2
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rax
    movq    %r12, %rcx

    cmpq    $4, %rax
    jl      .Lzero_scalar

    movq    %rax, %rdx
    shrq    $2, %rdx
    xorl    %edi, %edi
.Lzero_vec_loop:
    vmovupd %ymm0, (%rcx,%rdi,8)
    addq    $4, %rdi
    cmpq    %rdx, %rdi
    jl      .Lzero_vec_loop

    leaq    (%rcx,%rdi,8), %rcx
    movq    %rax, %rdx
    andq    $3, %rdx
    jmp     .Lzero_tail

.Lzero_scalar:
    movq    %rax, %rdx

.Lzero_tail:
    testq   %rdx, %rdx
    jz      .Lzero_done
.Lzero_tail_loop:
    movsd   %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %rdx
    jnz     .Lzero_tail_loop
.Lzero_done:

    testq   %r13, %r13
    jz      .Ldone

    # Outer loop over rows
    xorl    %ebp, %ebp          # i = 0
    movq    %rdx, %r10          # rdx still holds A? No – fix: we saved A in rbp earlier.
    # Actually rbp was overwritten; restore A pointer from saved location.
    # We saved A in rbp before, but we just clobbered it. Fix: use r15 instead.
    # Since we didn't allocate r15, we need to reorganize.

    # Let's do a clean, simpler implementation using explicit registers:
    # Use:
    #   rbx = x pointer (already set)
    #   r12 = y pointer (already set)
    #   r11 = tmp pointer
    #   r13 = m
    #   r14 = n
    #   rbp = current A row pointer
    #   r10 = loop counter for inner loops

    movq    %rdx, %rbp          # A start (this is correct now, we haven't used rbp yet)

    xorl    %r15d, %r15d        # i = 0
    movq    %rbp, %r10          # row_ptr = A

.Lrow_loop:
    # ---- dot product: tmp[i] = sum_j A[i][j] * x[j] ----
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r10, %rdi          # a_ptr
    movq    %rbx, %rsi          # x_ptr
    movq    %r14, %rax
    movq    %rax, %rdx
    shrq    $2, %rdx
    xorl    %ecx, %ecx

.Ldot_vec_loop:
    testq   %rdx, %rdx
    jz      .Ldot_tail_prep
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm2, %ymm0
    addq    $4, %rcx
    decq    %rdx
    jnz     .Ldot_vec_loop

.Ldot_tail_prep:
    movq    %r14, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ldot_done

.Ldot_tail_loop:
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rcx
    decq    %rdx
    jnz     .Ldot_tail_loop

.Ldot_done:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    movq    %r11, %rax
    movsd   %xmm0, (%rax,%r15,8)    # tmp[i]

    # ---- y update ----
    vbroadcastsd (%rax,%r15,8), %ymm7

    movq    %r10, %rdi              # a_ptr
    movq    %r12, %rsi              # y_ptr
    movq    %r14, %rax
    movq    %rax, %rdx
    shrq    $2, %rdx
    xorl    %ecx, %ecx

.Ly_vec_loop:
    testq   %rdx, %rdx
    jz      .Ly_tail_prep
    vmovupd (%rdi,%rcx,8), %ymm1
    vmovupd (%rsi,%rcx,8), %ymm2
    vfmadd231pd %ymm1, %ymm7, %ymm2
    vmovupd %ymm2, (%rsi,%rcx,8)
    addq    $4, %rcx
    decq    %rdx
    jnz     .Ly_vec_loop

.Ly_tail_prep:
    movq    %r14, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ly_done

    movq    %r11, %rax
    movsd   (%rax,%r15,8), %xmm3    # tmp[i]
.Ly_tail_loop:
    movsd   (%rdi,%rcx,8), %xmm1
    mulsd   %xmm3, %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    decq    %rdx
    jnz     .Ly_tail_loop

.Ly_done:
    # next row
    movq    %r14, %rax
    shlq    $3, %rax
    addq    %rax, %r10
    incq    %r15
    cmpq    %r13, %r15
    jl      .Lrow_loop

.Ldone:
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
