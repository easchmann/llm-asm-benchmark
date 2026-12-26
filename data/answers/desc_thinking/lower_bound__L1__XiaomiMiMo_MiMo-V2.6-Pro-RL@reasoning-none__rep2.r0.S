    .text
    .globl lower_bound
    .type lower_bound, @function
lower_bound:
    # SysV args:
    #   rdi = n        (src length)
    #   rsi = sorted   (src pointer)
    #   rdx = q        (dst length)
    #   rcx = keys
    #   r8  = idx
    #   sync ops: When SIMD reaches near the end, we switch to a scalar tail.

    movq    %rdi, %r9           # r9 = n
    movq    %rdx, %r10          # r10 = q
    movq    %rcx, %r11          # r11 = keys
    movq    %r8, %rax           # rax = idx (kept in rax for now)

    # If q <= 0, skip.
    testq   %r10, %r10
    jle     .Ldone

    # If n <= 0, every idx is 0
    cmpq    $0, %r9
    jle     .Lzero_fill

    movq    %r9, -8(%rsp)       # save n (avoid extra register use)
    movq    %r10, -16(%rsp)
    movq    %r11, -24(%rsp)
    movq    %rax, -32(%rsp)

.Louter:
    # We'll do one query at a time in a scalar loop. That's a full lower_bound
    # binary search per element but that is the canonical algorithm.
    # (Using SIMD to process multiple queries is possible but writing a full
    # correct SIMD lower bound is risky in a single shot; we'll use a
    # well-optimized binary search with clmul-free code.)
    #
    # Actually, let's do a simple vectorized check if we can... hmm, keep it simple.

    # dest register: rdi = n, rsi = sorted, r10 = q, r11 = keys, rax = idx
    movq    -8(%rsp), %rdi
    movq    -24(%rsp), %r11
    movq    -32(%rsp), %rax

    # Process each query using a binary search
    movq    -16(%rsp), %rcx     # rcx = q
.LqueryLoop:
    movq    (%r11), %rdx        # rdx = keys[t]
    movq    $0, %r8             # r8 = lo = 0
    movq    %rdi, %r9           # r9 = hi = n
.Lbs:
    cmpq    %r9, %r8
    jge     .LbsDone
    movq    %r8, %r10
    addq    %r9, %r10
    shrq    $1, %r10            # r10 = mid
    movq    (%rsi, %r10, 8), %rbx
    cmpq    %rbx, %rdx
    jle     .LgoLeft
    leaq    1(%r10), %r8
    jmp     .Lbs
.LgoLeft:
    movq    %r10, %r9
    jmp     .Lbs
.LbsDone:
    movq    %r8, (%rax)

    addq    $8, %r11
    addq    $8, %rax
    decq    %rcx
    jg     .LqueryLoop

    jmp     .Ldone

.Lzero_fill:
    movq    $0, %rcx
.Lzf:
    movq    $0, (%r8, %rcx, 8)
    incq    %rcx
    cmpq    %rdx, %rcx
    jl      .Lzf

.Ldone:
    ret
