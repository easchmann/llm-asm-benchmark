    .text
    .globl atax
    .type atax, @function

# atax(long m, long n, const double *A, const double *x, double *y, double *tmp)
#
# System V x86-64 calling convention:
#   %rdi = m
#   %rsi = n
#   %rdx = A
#   %rcx = x
#   %r8  = y
#   %r9  = tmp
#
# Computes y = A^T * (A * x)
# Step 1: tmp[i] = sum_j A[i*n+j] * x[j]   (i = 0..m-1)
# Step 2: y[j] = sum_i A[i*n+j] * tmp[i]   (j = 0..n-1)

atax:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rbp, %rsp
    sub     $16, %rsp          # align / spill space

    mov     %rdi, %r12         # m
    mov     %rsi, %r13         # n
    mov     %rdx, %r14         # A
    mov     %rcx, %r15         # x
    # %r8 = y, %r9 = tmp

    # Step 1: tmp = A * x
    # For each row i of A, compute dot product with x, store in tmp[i]
    #
    # tmp[i] = sum_{j=0}^{n-1} A[i*n + j] * x[j]

    xor     %r10, %r10         # row index i
    .Lrow_loop:
    cmp     %r12, %r10
    jae     .Lstep1_done

    # row_start = A + i*n
    mov     %r14, %rax
    imul    %r13, %rax
    add     %r14, %rax         # rax = A + i*n

    # Load x pointer
    mov     %r15, %rdi         # x pointer

    # Compute dot product of row and x
    # We'll accumulate in XMM registers
    xorps   %xmm0, %xmm0       # acc0 (even elements)
    xorps   %xmm1, %xmm1       # acc1 (odd elements)
    # We can use a simple loop:
    # for j in 0..n-1: acc += A_row[j] * x[j]

    mov     %r13, %rcx         # j counter = n
    # Use a loop that processes 2 doubles per iteration with SSE
    # But n can be odd, so we need to handle that.

    # Actually, let's do a simple scalar-ish loop with SSE loads
    # for clarity and correctness, processing 1 element at a time
    # but that's slow. Let's do 2 at a time.

    # Better: process in chunks. For correctness, handle n % 2.

    # Let's do: process pairs while j >= 2, then handle remainder.
    # j is in %rcx

    mov     %rax, %rsi         # A_row pointer

    # Loop: process 2 doubles per iteration
    # %rsi = A_row + 2*j
    # %rdi = x + 2*j
    # We need to track offset. Let's use j as index.

    # Actually, let's use a cleaner approach with indexed addressing.
    # We'll iterate with a counter and use scale indexing.

    # Let me rewrite: use %rcx as remaining count, pointers advancing by 2.

    mov     %r13, %rcx
    shrl    $1, %rcx           # rcx = n/2 (number of pairs)
    xor     %xmm2, %xmm2       # not needed
    # Pointers:
    # %rsi = A_row
    # %rdi = x
    # Each iteration: load 2 doubles from A_row, 2 from x, multiply, add to acc.

    # Let's use a proper loop.
    # We'll use %r11 as the pair counter.
    mov     %r13, %r11
    # r11 = n
    # Process min(n, even part)
    # Let's just loop n times, one double at a time, but use SSE for the multiply/add.
    # Actually, for simplicity and correctness, let's do it one at a time first,
    # then optimize if needed. But we want decent performance.

    # Let me do 2-at-a-time properly.

    # Save original n
    # r11 = n
    # If n is even, process n/2 pairs. If odd, process (n-1)/2 pairs + 1.

    # Let's use:
    # %r11 = number of full pairs = n / 2
    # %r12 was m, so use a different register
    # We have r10 (i), r12 (m), r13 (n), r14 (A), r15 (x)
    # Use r11 for pair count, and adjust.

    mov     %r13, %r11
    shrl    $1, %r11           # r11 = n >> 1
    test    $1, %r13
    jz      .Lno_odd_n

    # n is odd: we'll handle the last element separately
    # For now, let's just loop n times with single elements for simplicity.
    # This is slower but correct.

    .Ldot_single:
    # Simple loop: for each j, load A[j], x[j], multiply, add
    # This is O(n) with scalar ops but using SSE loads/mults
    # Let me just do a clean loop.

    # Actually, let me restart the dot product computation more carefully.
    # I'll use a loop that processes one double at a time.
    # This is simple and correct.

    xorps   %xmm0, %xmm0
    mov     %r13, %rcx         # rcx = n, loop counter
    test    %rcx, %rcx
    jz      .Lrow_dot_done

    .Ldot_iter:
    # Load A[i*n + j] and x[j]
    # A_row is in %rax (base), j in %rcx (but we'll decrement)
    # Let's use %rcx as j, starting at n-1? No, let's go forward.

    # Hmm, I'm getting tangled. Let me write it cleanly.

    # Reset:
    # %rax = A + i*n (row pointer)
    # %r15 = x
    # We need to compute sum of A[row+j] * x[j] for j=0..n-1

    # Let me use a forward loop with %rcx as j.
    xor     %rcx, %rcx
    test    %r13, %r13
    jz      .Lrow_dot_done
    .Ldot_f:
    cmp     %r13, %rcx
    jae     .Lrow_dot_done
    # j = %rcx
    movsd   (%rax,%rcx,8), %xmm1    # A[row + j]
    movsd   (%r15,%rcx,8), %xmm2    # x[j]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Ldot_f
    .Lrow_dot_done:
    # Store tmp[i] = %xmm0
    mov     %r10, %rax
    movsd   %xmm0, (%r9,%rax,8)
    inc     %r10
    jmp     .Lrow_loop
    .Lstep1_done:

    # Step 2: y[j] = sum_i A[i*n+j] * tmp[i]
    # For each column j, compute dot product of column j of A with tmp.
    # Column j of A is A[i*n + j] for i=0..m-1.
    # This is a strided access (stride = n doubles).

    xor     %r10, %r10         # column index j
    .Lcol_loop:
    cmp     %r13, %r10
    jae     .Ldone

    # Compute y[j] = sum_{i=0}^{m-1} A[i*n + j] * tmp[i]
    xorps   %xmm0, %xmm0
    xor     %rcx, %rcx         # i = 0
    .Lcol_dot:
    cmp     %r12, %rcx
    jae     .Lcol_dot_done
    # Load A[i*n + j]:
    # offset = i*n + j
    mov     %rcx, %rax
    imul    %r13, %rax
    add     %r10, %rax         # rax = i*n + j
    movsd   (%r14,%rax,8), %xmm1   # A[i*n+j]
    movsd   (%r9,%rcx,8), %xmm2    # tmp[i]
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %rcx
    jmp     .Lcol_dot
    .Lcol_dot_done:
    # Store y[j]
    mov     %r10, %rax
    movsd   %xmm0, (%r8,%rax,8)
    inc     %r10
    jmp     .Lcol_loop

    .Ldone:
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret

    .size atax, .-atax
