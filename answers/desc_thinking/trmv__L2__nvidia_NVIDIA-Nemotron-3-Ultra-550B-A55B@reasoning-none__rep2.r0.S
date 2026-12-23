.section .text
.global trmv
.type trmv, @function
trmv:
    # Input registers (System V AMD64 ABI):
    #   rdi = n (long)
    #   rsi = L (const double*)
    #   rdx = x (const double*)
    #   rcx = y (double*)

    testq   %rdi, %rdi          # if n == 0 return (n>=1 per spec, but safe)
    jle     .Lreturn

    # Save callee-saved registers we will use
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          # rbp = n
    movq    %rsi, %r12          # r12 = L base
    movq    %rdx, %r13          # r13 = x base
    movq    %rcx, %r14          # r14 = y base

    xorl    %ebx, %ebx          # ebx = row index i = 0

.Louter:
    # Each row i: compute y[i] = sum_{j=0..i} L[i,j] * x[j]
    # We'll process two columns per loop using 128-bit (2 doubles) loads where possible.
    # Set up pointers for this row
    leaq    (%r12,%rbx,8), %r15         # r15 = &L[i,0]  (since row-major stride = n*8, but we need i*n + j)
    # Actually L is row-major with leading dimension n. So element (i,j) at L[i*n + j].
    # We have row index in rbx. Compute row base = L + i*n*8.
    imulq   %rbp, %rbx                  # rbx = i * n  (temporarily)
    leaq    (%r12,%rbx,8), %r15         # r15 = &L[i,0]
    movq    %rbx, %r8                   # save i*n in r8
    movl    %ebx, %ebx                  # restore i in ebx (from imul low 32 bits? careful)
    # Better: keep i in a separate register.
    # Let's restructure: keep i in %r10, compute row base each iteration.

.Lrestart_outer:
    # We'll redo with cleaner register assignment.
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.Lreturn:
    ret

# Let's write a correct version from scratch below.

.section .text
.global trmv
.type trmv, @function
trmv:
    # rdi=n, rsi=L, rdx=x, rcx=y
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbp          # n
    movq    %rsi, %r12          # L
    movq    %rdx, %r13          # x
    movq    %rcx, %r14          # y

    xorl    %ebx, %ebx          # i = 0
    xorl    %r15d, %r15d        # clear high bits

.Lrow_loop:
    # compute row base = L + i * n * 8
    movq    %rbx, %rax
    imulq   %rbp, %rax          # rax = i * n
    leaq    (%r12,%rax,8), %r15 # r15 = &L[i,0]

    # We'll compute dot product of row i (length i+1) with x[0..i]
    # Use scalar loop for simplicity and because triangular access is not contiguous for vectorization across rows.
    # But we can vectorize within a row: process two doubles at a time.
    xorpd   %xmm0, %xmm0        # accumulator
    xorl    %eax, %eax          # j = 0
    movq    %rbx, %r8           # r8 = i (row length - 1)

    # Check if we can do 128-bit loads (need at least 2 elements)
    cmpq    $1, %r8
    jl      .Lscalar_only       # i == 0, only one element

    # Vector loop: process two elements per iteration
    # We'll loop while j+1 <= i
    leaq    1(%r8), %r9         # r9 = i+1 (number of elements)
    shrq    %r9                 # r9 = (i+1)/2  (floor)
    testq   %r9, %r9
    jz      .Lscalar_tail

.Lvec_loop:
    movupd  (%r15,%rax,8), %xmm1        # load L[i,j], L[i,j+1]
    movupd  (%r13,%rax,8), %xmm2        # load x[j], x[j+1]
    mulpd   %xmm2, %xmm1
    addpd   %xmm1, %xmm0
    addq    $2, %rax
    decq    %r9
    jnz     .Lvec_loop

    # Horizontal add of xmm0
    movapd  %xmm0, %xmm1
    unpd    %xmm0, %xmm1        # haddpd not available in SSE2? Actually haddpd is SSE3.
    # Use SSE2: movhlps + add
    movhlps %xmm0, %xmm1
    addsd   %xmm1, %xmm0

    # Check if odd number of elements (i+1 odd)
    testb   $1, %r8b            # (i+1) & 1  -> but r8 = i, so (i+1) odd <=> i even
    jz      .Lstore_result

.Lscalar_tail:
    # Process last element if odd count
    movsd   (%r15,%rax,8), %xmm1
    mulsd   (%r13,%rax,8), %xmm1
    addsd   %xmm1, %xmm0
    jmp     .Lstore_result

.Lscalar_only:
    # i == 0, only j=0
    movsd   (%r15), %xmm0
    mulsd   (%r13), %xmm0

.Lstore_result:
    movsd   %xmm0, (%r14,%rbx,8)   # y[i] = sum

    incq    %rbx
    cmpq    %rbp, %rbx
    jne     .Lrow_loop

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret

.size trmv, .-trmv
