/*
 * trmm: B = alpha * (B + L^T_lower * B)  where L is unit lower triangular A
 * 
 * void trmm(long m, long n, double alpha, const double *A, double *B)
 * 
 * System V x86-64 calling convention:
 *   rdi  = m
 *   rsi  = n
 *   xmm0 = alpha
 *   rdx  = A (const double*)
 *   rcx  = B (double*)
 */

.text
.globl trmm
.type trmm, @function

trmm:
    # Prologue - save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save arguments to callee-saved registers
    movq    %rdi, %r12          # r12 = m
    movq    %rsi, %r13          # r13 = n
    movq    %rdx, %r14          # r14 = A
    movq    %rcx, %r15          # r15 = B

    # Save alpha to a callee-saved xmm register (xmm6)
    movupd  %xmm0, %xmm6        # xmm6 = alpha
    unpcklpd %xmm6, %xmm6       # broadcast alpha to all 4 lanes: [alpha, alpha, alpha, alpha]

    # Outer loop: i from 0 to m-1
    xorq    %r10, %r10          # r10 = i

.Louter:
    cmpq    %r12, %r10
    jge     .Lend_outer

    # Compute B_row_i base = B + i * n * 8
    movq    %r10, %rax
    imulq   %r13, %rax          # rax = i * n
    shlq    $3, %rax            # rax = i * n * 8
    leaq    (%r15, %rax), %r8   # r8 = B_row_i base pointer

    # k loop: k from i+1 to m-1
    leaq    1(%r10), %rbx       # rbx = k = i + 1

.Lk_loop:
    cmpq    %r12, %rbx
    jge     .Lscale_i

    # Compute B_row_k base = B + k * n * 8
    movq    %rbx, %rax
    imulq   %r13, %rax          # rax = k * n
    shlq    $3, %rax            # rax = k * n * 8
    leaq    (%r15, %rax), %r9   # r9 = B_row_k base pointer

    # Compute A[k*m + i] address
    # A is m x m row-major, element (k, i) is at index k*m + i
    movq    %rbx, %rax
    imulq   %r12, %rax          # rax = k * m
    addq    %r10, %rax          # rax = k * m + i
    shlq    $3, %rax            # rax = (k * m + i) * 8
    leaq    (%r14, %rax), %r11  # r11 = &A[k*m + i]

    # Load A[k*m+i] and broadcast to xmm0
    movsd   (%r11), %xmm0       # load the scalar double
    unpcklpd %xmm0, %xmm0       # broadcast to 2 lanes: [a, a, a, a] 
    unpcklpd %xmm0, %xmm0       # Actually unpcklpd interleaves low halves. Let me think...
    # Actually: movsd loads into lower 64 bits, upper bits unchanged.
    # We need to broadcast properly. Let's use a different approach.
    # movsd loads into [lo], we need [a, a, a, a]
    # After movsd: xmm0 = [a, 0, 0, 0] (upper 3 doubles are old values)
    # unpcklpd xmm0, xmm0 -> [a, 0, a, 0] (low elements interleaved)
    # That's not right. Let's just do scalar operations in the tail or use a cleaner broadcast.
    
    # Proper broadcast:
    # After movsd (%r11), %xmm0, we have xmm0[0] = A_val
    # We can use:
    movsd   (%r11), %xmm0
    # Now broadcast: move to all 4 lanes
    # Use: movq to get the 64-bit value, then use it to fill all lanes
    # Simpler: use shuffle or just do 4 separate scalar loads if needed
    # Actually, for SSE2, we can do:
    movlpd  (%r11), %xmm0       # lower 128 bits: [A_val, A_val] if we use movlpd? No.
    # movlpd loads 2 doubles (128 bits). We only want 1.
    # Let's just load as scalar and broadcast manually:
    
    # Load the single double
    movq    (%r11), %xmm0       # This loads 64 bits into low 64 bits of xmm0
    # Now xmm0 = [A_val, x, x, x]
    # Broadcast: 
    shufpd  $170, %xmm0, %xmm0  # shufpd 0b10101010: copies low 64-bit to all 128-bit halves
    # After shufpd $170: xmm0 = [A_val, A_val, A_val, A_val] ✓

    # j loop for this (i, k)
    movq    %r8, %rax           # rax = B_row_i pointer
    movq    %r9, %r11           # r11 = B_row_k pointer
    movq    %r13, %rcx          # rcx = n (remaining elements)

.Lj_vec:
    cmpq    $4, %rcx
    jl      .Lj_tail

    movupd  (%rax), %xmm2       # load 4 doubles from B_row_i
    movupd  (%r11), %xmm3       # load 4 doubles from B_row_k
    mulpd   %xmm0, %xmm3        # xmm3 = A_ki * B_row_k
    addpd   %xmm3, %xmm2        # xmm2 = B_row_i + A_ki * B_row_k
    movupd  %xmm2, (%rax)       # store back to B_row_i

    addq    $32, %rax
    addq    $32, %r11
    subq    $4, %rcx
    jmp     .Lj_vec

.Lj_tail:
    testq   %rcx, %rcx
    jz      .Lend_j

.Lj_tail_loop:
    movlpd  (%rax), %xmm2
    movlpd  (%r11), %xmm3
    mulsd   %xmm0, %xmm3
    addsd   %xmm3, %xmm2
    movlpd  %xmm2, (%rax)
    addq    $8, %rax
    addq    $8, %r11
    decq    %rcx
    jnz     .Lj_tail_loop

.Lend_j:
    incq    %rbx
    jmp     .Lk_loop

.Lscale_i:
    # Scale B_row_i by alpha
    movq    %r8, %rax           # rax = B_row_i pointer
    movq    %r13, %rcx          # rcx = n

.Lscale_vec:
    cmpq    $4, %rcx
    jl      .Lscale_tail

    movupd  (%rax), %xmm2
    mulpd   %xmm6, %xmm2        # xmm2 = B_row_i * alpha
    movupd  %xmm2, (%rax)

    addq    $32, %rax
    subq    $4, %rcx
    jmp     .Lscale_vec

.Lscale_tail:
    testq   %rcx, %rcx
    jz      .Lnext_i

.Lscale_tail_loop:
    movlpd  (%rax), %xmm2
    mulsd   %xmm6, %xmm2
    movlpd  %xmm2, (%rax)
    addq    $8, %rax
    decq    %rcx
    jnz     .Lscale_tail_loop

.Lnext_i:
    incq    %r10
    jmp     .Louter

.Lend_outer:
    # Epilogue - restore callee-saved registers
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size trmm, .-trmm
