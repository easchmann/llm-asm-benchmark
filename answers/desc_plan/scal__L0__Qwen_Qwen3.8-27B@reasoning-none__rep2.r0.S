    .text
    .globl scal
    .type scal, @function

scal:
    # Arguments:
    #   rdi = n (long)
    #   rsi = a (double, passed on stack for System V ABI for double args? No, rsi is for second arg)
    #   Wait, System V AMD64 ABI:
    #   int/long/int64_t: first 6 in rdi, rsi, rdx, rcx, r8, r9
    #   float/double: first 8 in xmm0-xmm7, rest on stack
    #   So for `void scal(long n, double a, double *x)`:
    #   rdi = n
    #   xmm0 = a (first double)
    #   rdx = x (pointer)
    #   Wait, let me double check the ABI.
    #   "The first six integer or pointer arguments are passed in RDI, RSI, RDX, RCX, R8 and R9."
    #   "The first eight floating-point arguments are passed in XMM0 through XMM7."
    #   The arguments are allocated in order.
    #   arg 1: n (long) -> rdi
    #   arg 2: a (double) -> xmm0
    #   arg 3: x (double*) -> rdx
    #   So rdx holds x, not rsi. rsi is not used for a.
    #   Let me re-read the plan. The plan said "rsi: Holds a". That is likely a mistake in the plan's ABI assumption.
    #   I must correct this. a is in xmm0. x is in rdx.

    # Prologue
    pushq %rbx
    pushq %r12
    subq $16, %rsp    # align stack to 16 bytes? pushq twice makes rsp 16-byte aligned if it was before?
                      # Original rsp is 16-byte aligned at function entry? No, caller ensures 16-byte alignment.
                      # After two pushes, rsp is 16-byte aligned again? 16-8-8 = 0 mod 16. Yes.
                      # But we use r12, rbx.

    # Save n in r12
    movq %rdi, %r12

    # Load a from xmm0 into ymm1 (broadcast)
    # Since a is in xmm0, we can broadcast it to ymm1
    vbroadcastsd %xmm0, %ymm1

    # x pointer is in rdx, n is in rdi (and r12)
    # We will use rdi as the counter
    # We will use rdx as the pointer

    # Check if n >= 4 for vector loop
    cmpq $4, %rdi
    jl 1f  # if n < 4, jump to tail

0:
    # Vector loop
    vmovupd %ymm0, (%rdx)      # load 4 doubles from rdx
    vmulpd %ymm1, %ymm0        # multiply by a
    vmovupd %ymm0, (%rdx)      # store back
    addq $32, %rdx             # advance pointer
    subq $4, %rdi              # decrement counter
    cmpq $4, %rdi
    jge 0b                     # if n >= 4, continue

1:
    # Tail loop (scalar)
    testq %rdi, %rdi
    je 2f

3:
    movsd (%rdx), %xmm0        # load 1 double
    mulsd %xmm1, %xmm0         # multiply by a (xmm1 contains a in low 64 bits)
    movsd %xmm0, (%rdx)        # store back
    addq $8, %rdx
    subq $1, %rdi
    testq %rdi, %rdi
    jne 3b

2:
    # Epilogue
    addq $16, %rsp
    popq %r12
    popq %rbx
    vzeroupper                 # good practice after AVX
    ret

    .size scal, .-scal
