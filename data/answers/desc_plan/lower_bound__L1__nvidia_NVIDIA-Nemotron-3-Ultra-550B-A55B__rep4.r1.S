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
    movq    %r8, %r13           # idx
    movq    %rdx, %r14          # q
    # rsi = sorted (remains in rsi)

    # Compute vector chunk count (q/4) and scalar tail count (q%4)
    movq    %r14, %rdi
    shrq    $2, %rdi            # rdi = number of 4-key chunks
    movq    %r14, %rdx
    andq    $3, %rdx            # rdx = remaining keys (0..3)

    # Macro for branchless binary search
    # Input:  key in \key_reg, n in rbx, sorted base in rsi
    # Output: lower-bound index in \result_reg
    # Clobbers: r8, r9, r10, r11, \result_reg
    .macro BINARY_SEARCH key_reg, result_reg
        xorq    \result_reg, \result_reg      # low = 0
        movq    %rbx, %r8                     # high = n
    1:  cmpq    \result_reg, %r8
        jge     2f
        leaq    (\result_reg, %r8), %r9       # mid = (low + high) / 2
        shrq    $1, %r9
        movq    (%rsi, %r9, 8), %r10          # val = sorted[mid]
        leaq    1(%r9), %r11                  # mid + 1
        cmpq    \key_reg, %r10
        cmovge  %r9, %r8                      # if (val >= key) high = mid
        cmovl   %r11, \result_reg             # else low = mid + 1
        jmp     1b
    2:
    .endm

    # -------- Vectorized main loop (4 keys per iteration) --------
    testq   %rdi, %rdi
    jz      .Ltail
    .p2align 4
.Lvector_loop:
    vmovdqu (%r12), %ymm0           # load 4 keys
    addq    $32, %r12               # advance keys pointer
    vpxor   %ymm1, %ymm1, %ymm1     # clear result vector

    # Key 0
    vpextrq $0, %ymm0, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $0, %rcx, %ymm1, %ymm1

    # Key 1
    vpextrq $1, %ymm0, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $1, %rcx, %ymm1, %ymm1

    # Key 2
    vpextrq $2, %ymm0, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $2, %rcx, %ymm1, %ymm1

    # Key 3
    vpextrq $3, %ymm0, %rax
    BINARY_SEARCH %rax, %rcx
    vpinsrq $3, %rcx, %ymm1, %ymm1

    vmovdqu %ymm1, (%r13)           # store 4 indices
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
