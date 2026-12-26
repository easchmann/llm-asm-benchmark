.section .text
.globl mvt
.type mvt, @function
.p2align 4
mvt:
    # ------------------------------------------------------------
    # Prologue: save callee-saved registers
    # ------------------------------------------------------------
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ------------------------------------------------------------
    # Argument registers (System V AMD64):
    #   RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
    # ------------------------------------------------------------
    mov     %rdi, %r11          # R11 = n (preserve original n)
    mov     %rsi, %r13          # R13 = x1 base
    mov     %rdx, %r14          # R14 = x2 base
    mov     %rcx, %r15          # R15 = y_1 base
    mov     %r8,  %rbx          # RBX = y_2 base
    mov     %r9,  %rbp          # RBP = A base

    # ------------------------------------------------------------
    # Precompute constants
    # ------------------------------------------------------------
    mov     %r11, %r10          # R10 = outer loop counter (n)
    mov     %r11, %r12          # R12 = n
    shl     $3, %r12            # R12 = n * 8  (row stride in bytes)
    mov     %r12, %r8           # R8  = row stride
    and     $-32, %r8           # R8  = (n & ~3) * 8  (vector loop byte limit)

    # ------------------------------------------------------------
    # Initialize pointers for the outer loop
    # ------------------------------------------------------------
    mov     %rbp, %rax          # RAX = current row of A
    mov     %r13, %rsi          # RSI = current x1 element
    mov     %rbx, %rdi          # RDI = current y_2 element
    # R14 = x2 base (constant)
    # R15 = y_1 base (constant)

    # ------------------------------------------------------------
    # Outer loop: for each row j = 0 .. n-1
    # ------------------------------------------------------------
.outer_loop:
    # Broadcast y_2[j] to all 4 lanes of YMM4
    vmovsd  (%rdi), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Zero the dot-product accumulator (YMM0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # --------------------------------------------------------
    # Inner vector loop: process 4 doubles per iteration
    # --------------------------------------------------------
    xor     %rcx, %rcx                  # RCX = byte offset = 0
.inner_vec_loop:
    vmovupd (%rax,%rcx), %ymm1          # load A[j][i..i+3]
    vmovupd (%r15,%rcx), %ymm2          # load y_1[i..i+3]
    vmovupd (%r14,%rcx), %ymm3          # load x2[i..i+3]

    # acc += A * y_1
    vmulpd  %ymm1, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    # x2 += y_2[j] * A
    vmulpd  %ymm4, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%r14,%rcx)          # store updated x2

    add     $32, %rcx                   # advance by 4*8 = 32 bytes
    cmp     %r8, %rcx
    jne     .inner_vec_loop

    # --------------------------------------------------------
    # Scalar remainder loop: handle n % 4 elements
    # --------------------------------------------------------
.inner_scl_loop:
    cmp     %r12, %rcx                  # R12 = n*8 (full row size)
    jge     .end_inner_scl

    vmovsd  (%rax,%rcx), %xmm1          # A[j][i]
    vmovsd  (%r15,%rcx), %xmm2          # y_1[i]
    vmovsd  (%r14,%rcx), %xmm3          # x2[i]

    # acc += A * y_1  (accumulate into low lane of YMM0)
    vmulsd  %xmm2, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # x2 += y_2[j] * A  (low lane of YMM4 holds y_2[j])
    vmulsd  %xmm4, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, (%r14,%rcx)

    add     $8, %rcx
    jmp     .inner_scl_loop
.end_inner_scl:

    # --------------------------------------------------------
    # Horizontal reduction of YMM0 -> scalar in XMM0
    # --------------------------------------------------------
    vextractf128 $1, %ymm0, %xmm5       # high 128 bits
    vaddpd  %xmm5, %xmm0, %xmm0         # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0         # horizontal add: XMM0[0] = total sum

    # --------------------------------------------------------
    # x1[j] += reduced sum
    # --------------------------------------------------------
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

    # --------------------------------------------------------
    # Advance to next row
    # --------------------------------------------------------
    add     %r12, %rax                  # next row of A (stride n*8)
    add     $8, %rsi                    # next x1 element
    add     $8, %rdi                    # next y_2 element

    dec     %r10                        # decrement outer counter
    jnz     .outer_loop

    # ------------------------------------------------------------
    # Epilogue: restore callee-saved registers and return
    # ------------------------------------------------------------
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size mvt, .-mvt
