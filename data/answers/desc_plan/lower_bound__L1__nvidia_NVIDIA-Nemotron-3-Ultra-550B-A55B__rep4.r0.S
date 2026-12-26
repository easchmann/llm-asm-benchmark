.section .text
.global lower_bound
.type lower_bound, @function

lower_bound:
    # Prologue: save callee-saved registers
    push    rbx
    push    r12
    push    r13
    push    r14

    # Move arguments to callee-saved registers
    mov     rbx, rdi          # n
    mov     r12, rcx          # keys
    mov     r13, r8           # idx
    mov     r14, rdx          # q
    # rsi = sorted (remains in rsi)

    # Compute vector chunk count (q/4) and scalar tail count (q%4)
    mov     rdi, r14
    shr     rdi, 2            # rdi = number of 4-key chunks
    mov     rdx, r14
    and     rdx, 3            # rdx = remaining keys (0..3)

    # Macro for branchless binary search
    # Input:  key in \key_reg, n in rbx, sorted base in rsi
    # Output: lower-bound index in \result_reg
    # Clobbers: r8, r9, r10, r11, \result_reg
    .macro BINARY_SEARCH key_reg, result_reg
        xor     \result_reg, \result_reg      # low = 0
        mov     r8, rbx                       # high = n
    1:  cmp     \result_reg, r8
        jge     2f
        lea     r9, [\result_reg + r8]        # mid = (low + high) / 2
        shr     r9, 1
        mov     r10, [rsi + r9*8]             # val = sorted[mid]
        lea     r11, [r9 + 1]                 # mid + 1
        cmp     r10, \key_reg
        cmovge  r8, r9                        # if (val >= key) high = mid
        cmovl   \result_reg, r11              # else low = mid + 1
        jmp     1b
    2:
    .endm

    # -------- Vectorized main loop (4 keys per iteration) --------
    test    rdi, rdi
    jz      .Ltail
    .p2align 4
.Lvector_loop:
    vmovdqu ymm0, [r12]           # load 4 keys
    add     r12, 32               # advance keys pointer
    vpxor   ymm1, ymm1, ymm1      # clear result vector

    # Key 0
    vpextrq rax, ymm0, 0
    BINARY_SEARCH rax, rcx
    vpinsrq ymm1, ymm1, rcx, 0

    # Key 1
    vpextrq rax, ymm0, 1
    BINARY_SEARCH rax, rcx
    vpinsrq ymm1, ymm1, rcx, 1

    # Key 2
    vpextrq rax, ymm0, 2
    BINARY_SEARCH rax, rcx
    vpinsrq ymm1, ymm1, rcx, 2

    # Key 3
    vpextrq rax, ymm0, 3
    BINARY_SEARCH rax, rcx
    vpinsrq ymm1, ymm1, rcx, 3

    vmovdqu [r13], ymm1           # store 4 indices
    add     r13, 32               # advance idx pointer
    dec     rdi
    jnz     .Lvector_loop

    # -------- Scalar tail loop (1–3 remaining keys) --------
.Ltail:
    test    rdx, rdx
    jz      .Ldone
    .p2align 4
.Ltail_loop:
    mov     rax, [r12]            # load key
    add     r12, 8
    BINARY_SEARCH rax, rcx
    mov     [r13], rcx            # store index
    add     r13, 8
    dec     rdx
    jnz     .Ltail_loop

.Ldone:
    # Epilogue: restore callee-saved registers
    pop     r14
    pop     r13
    pop     r12
    pop     rbx
    ret

.size lower_bound, .-lower_bound
