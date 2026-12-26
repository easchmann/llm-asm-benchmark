.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14

    # Move arguments to callee-saved registers
    movq    %rdi, %rbx          # n
    movq    %rcx, %r12          # keys
    movq    %r8,  %r13          # idx
    movq    %rdx, %r14          # q
    # rsi = sorted (remains in rsi)

    # Compute vector chunk count (q/4) and scalar tail count (q%4)
    movq    %r14, %rdi
    shrq    $2, %rdi            # rdi = number of 4-key chunks
    movq    %r14, %rdx
    andq    $3, %rdx            # rdx = remaining keys (0..3)

    # Macro for branchless binary search with unique labels
    # Input:  key in \key_reg, n in rbx, sorted base in rsi
    # Output: lower-bound index in \result_reg
    # Clobbers: r8, r9, r10, r11, \result_reg
    .macro BINARY_SEARCH key_reg, result_reg
        xorq    \result_reg, \result_reg      # low = 0
        movq    %rbx, %r8                     # high = n
    .Lloop_\@:
        cmpq    \result_reg, %r8
        jge     .Ldone_\@
        # mid = low + (high - low) / 2  (overflow-safe)
        movq    %r8, %r9
        subq    \result_reg, %r9
        shrq    $1, %r9
        addq    \result_reg, %r9
        movq    (%rsi, %r9, 8), %r10          # val = sorted[mid]
        leaq    1(%r9), %r11                  # mid + 1
        cmpq    \key_reg, %r10
        cmovge  %r9, %r8                      # if (val >= key) high = mid
        cmovl   %r11, \result_reg             # else low = mid + 1
        jmp     .Lloop_\@
    .Ldone_\@:
    .endm

    # -------- Vectorized main loop (4 keys per iteration) --------
    testq   %rdi, %rdi
    jz      .Ltail
    .p2align 4
.Lvector_loop:
    vmovdqu (%r12), %ymm0           # load 4 keys (256 bits)
    addq    $32, %r12               # advance keys pointer

    # Split YMM0 into two XMM registers: low 128 bits (keys 0,1) and high 128 bits (keys 2,3)
    vextracti128 $0, %ymm0, %xmm0   # keys 0,1
    vextracti128 $1, %ymm0, %xmm1   # keys 2,3

    # Clear result XMM registers
    vpxor   %xmm2, %xmm2, %xmm2     # will hold results for keys 0,1
    vpxor   %xmm3, %xmm3, %xmm3     # will hold results for keys 2,3

    # Key 0
    vpextrq $0, %xmm0, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $0, %rcx, %xmm2, %xmm2

    # Key 1
    vpextrq $1, %xmm0, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $1, %rcx, %xmm2, %xmm2

    # Key 2
    vpextrq $0, %xmm1, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $0, %rcx, %xmm3, %xmm3

    # Key 3
    vpextrq $1, %xmm1, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $1, %rcx, %xmm3, %xmm3

    # Combine the two XMM result registers into one YMM register
    vmovdqa %xmm2, %xmm4            # ymm4[127:0] = xmm2, upper zeroed
    vinserti128 $1, %xmm3, %ymm4, %ymm4  # insert xmm3 into upper 128 bits

    vmovdqu %ymm4, (%r13)           # store 4 indices
    addq    $32, %r13               # advance idx pointer
    decq    %rdi
    jnz     .Lvector_loop

    # -------- Scalar tail loop (1–3 remaining keys) --------
.Ltail:
    testq   %rdx, %rdx
    jz      .Ldone
    .p2align 4
.Ltail_loop:
    movq    (%r12), %rax            # load key
    addq    $8, %r12
    BINARY_SEARCH %rax, %rcx
    movq    %rcx, (%r13)            # store index
    addq    $8, %r13
    decq    %rdx
    jnz     .Ltail_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size lower_bound, .-lower_bound
