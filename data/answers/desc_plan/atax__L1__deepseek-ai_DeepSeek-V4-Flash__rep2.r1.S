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

    # Save arguments that we need to preserve
    movq    %rdi, %r13          # m
    movq    %rsi, %r14          # n
    movq    %rdx, %rbp          # A pointer (will use rbp for row start)
    movq    %rcx, %rbx          # x pointer
    movq    %r8,  %r12          # y pointer (preserve original)
    movq    %r9,  %r11          # tmp pointer

    # Zero y[0..n-1] using AVX2
    vxorpd  %ymm0, %ymm0, %ymm0
    movq    %r14, %rax          # n
    movq    %r12, %rcx          # y pointer

    # Check if n >= 4
    cmpq    $4, %rax
    jl      .Lzero_scalar

    # Vectorized zeroing loop (4 at a time)
    movq    %rax, %rdx
    shrq    $2, %rdx            # number of 4-element chunks
    xorl    %edi, %edi
.Lzero_vec_loop:
    vmovupd %ymm0, (%rcx,%rdi,8)
    addq    $4, %rdi
    cmpq    %rdx, %rdi
    jl      .Lzero_vec_loop

    # Handle remaining elements
    leaq    (%rcx,%rdi,8), %rcx
    movq    %rax, %rdx
    andq    $3, %rdx            # remainder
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

    # Check if m == 0 (won't happen per spec, but safe)
    testq   %r13, %r13
    jz      .Ldone

    # Outer loop over rows i = 0 to m-1
    xorl    %ebx, %ebx          # i = 0
    movq    %rbp, %r10          # current row pointer

.Lrow_loop:
    # ---- First inner loop: compute tmp[i] = sum_j A[i][j] * x[j] ----
    # r10 = row start, rbx = i
    vxorpd  %ymm0, %ymm0, %ymm0    # accumulator = 0.0
    movq    %r10, %rdi             # a_ptr = row start
    movq    %rbx, %rsi             # x_ptr = x  (rbx still has x pointer from prologue; fix below)
    movq    %r14, %rax             # n
    movq    %rax, %rdx
    shrq    $2, %rdx               # vector count
    xorl    %ecx, %ecx

    # Vectorized loop: 4 columns at a time
.Ldot_vec_loop:
    testq   %rdx, %rdx
    jz      .Ldot_tail_prep
    vmovupd (%rdi,%rcx,8), %ymm1   # A[i][j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm2   # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0  # acc += A * x
    addq    $4, %rcx
    decq    %rdx
    jnz     .Ldot_vec_loop

.Ldot_tail_prep:
    movq    %r14, %rdx
    andq    $3, %rdx               # remainder count
    testq   %rdx, %rdx
    jz      .Ldot_done

    # Scalar tail
.Ldot_tail_loop:
    movsd   (%rdi,%rcx,8), %xmm1
    movsd   (%rsi,%rcx,8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0
    incq    %rcx
    decq    %rdx
    jnz     .Ldot_tail_loop

.Ldot_done:
    # Reduce vector accumulator to scalar
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Store tmp[i]
    movq    %r11, %rax
    movsd   %xmm0, (%rax,%rbx,8)      # tmp[i] = scalar

    # ---- Second inner loop: update y[j] += A[i][j] * tmp[i] ----
    # Broadcast tmp[i] to all 4 lanes
    vbroadcastsd (%rax,%rbx,8), %ymm7

    movq    %r10, %rdi                # a_ptr = row start
    movq    %r12, %rsi                # y_ptr = y
    movq    %r14, %rax                # n
    movq    %rax, %rdx
    shrq    $2, %rdx                  # vector count
    xorl    %ecx, %ecx

    # Vectorized loop: 4 columns at a time
.Ly_vec_loop:
    testq   %rdx, %rdx
    jz      .Ly_tail_prep
    vmovupd (%rdi,%rcx,8), %ymm1      # A[i][j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm2      # y[j..j+3]
    vfmadd231pd %ymm1, %ymm7, %ymm2   # y = y + A*tmp
    vmovupd %ymm2, (%rsi,%rcx,8)      # store back
    addq    $4, %rcx
    decq    %rdx
    jnz     .Ly_vec_loop

.Ly_tail_prep:
    movq    %r14, %rdx
    andq    $3, %rdx
    testq   %rdx, %rdx
    jz      .Ly_done

    # Scalar tail
    movq    %r11, %rax
    movsd   (%rax,%rbx,8), %xmm3      # tmp[i]
.Ly_tail_loop:
    movsd   (%rdi,%rcx,8), %xmm1      # A[i][j]
    mulsd   %xmm3, %xmm1              # A*tmp
    movsd   (%rsi,%rcx,8), %xmm2      # y[j]
    addsd   %xmm1, %xmm2              # y += A*tmp
    movsd   %xmm2, (%rsi,%rcx,8)
    incq    %rcx
    decq    %rdx
    jnz     .Ly_tail_loop

.Ly_done:
    # Advance to next row
    movq    %r14, %rax
    shlq    $3, %rax                  # n * 8 bytes
    addq    %rax, %r10                # next row pointer

    incq    %rbx                      # i++
    cmpq    %r13, %rbx
    jl      .Lrow_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

    .size atax, .-atax
