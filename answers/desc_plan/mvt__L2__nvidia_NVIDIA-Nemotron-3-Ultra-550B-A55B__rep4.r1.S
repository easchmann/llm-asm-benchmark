.section .text
.globl mvt
.type mvt, @function
.p2align 4
mvt:
    # ------------------------------------------------------------
    # Prologue: save only RBX (callee-saved) for inner loop offset
    # ------------------------------------------------------------
    push    %rbx

    # ------------------------------------------------------------
    # Argument registers (System V AMD64):
    #   RDI = n, RSI = x1, RDX = x2, RCX = y_1, R8 = y_2, R9 = A
    # ------------------------------------------------------------
    mov     %rdi, %r10          # R10 = n (outer loop counter)
    mov     %r8,  %rdi          # RDI = current y_2 element (from R8)
    # RSI = current x1 element (already)
    # RDX = x2 base (already)
    # RCX = y_1 base (already)
    # R9  = A base (already)

    # ------------------------------------------------------------
    # Precompute constants
    # ------------------------------------------------------------
    mov     %r10, %r11          # R11 = n
    shl     $3, %r11            # R11 = n * 8  (row stride in bytes)
    mov     %r11, %r8           # R8  = row stride
    and     $-32, %r8           # R8  = (n & ~3) * 8  (vector loop byte limit)

    # ------------------------------------------------------------
    # Initialize pointers for the outer loop
    # ------------------------------------------------------------
    mov     %r9, %rax           # RAX = current row of A
    # RSI = current x1 (already)
    # RDI = current y_2 (already)
    # RDX = x2 base (constant)
    # RCX = y_1 base (constant)

    # ------------------------------------------------------------
    # Outer loop: for each row i = 0 .. n-1
    # ------------------------------------------------------------
.outer_loop:
    # Broadcast y_2[i] to all 4 lanes of YMM4
    vmovsd  (%rdi), %xmm4
    vbroadcastsd %xmm4, %ymm4

    # Zero the dot-product accumulator (YMM0)
    vxorpd  %ymm0, %ymm0, %ymm0

    # --------------------------------------------------------
    # Inner vector loop: process 4 doubles per iteration
    # --------------------------------------------------------
    xor     %rbx, %rbx                  # RBX = byte offset = 0
.inner_vec_loop:
    vmovupd (%rax,%rbx), %ymm1          # load A[i][j..j+3]
    vmovupd (%rcx,%rbx), %ymm2          # load y_1[j..j+3]
    vmovupd (%rdx,%rbx), %ymm3          # load x2[j..j+3]

    # acc += A * y_1
    vmulpd  %ymm1, %ymm2, %ymm5
    vaddpd  %ymm5, %ymm0, %ymm0

    # x2 += y_2[i] * A
    vmulpd  %ymm4, %ymm1, %ymm5
    vaddpd  %ymm5, %ymm3, %ymm3
    vmovupd %ymm3, (%rdx,%rbx)          # store updated x2

    add     $32, %rbx                   # advance by 4*8 = 32 bytes
    cmp     %r8, %rbx
    jne     .inner_vec_loop

    # --------------------------------------------------------
    # Scalar remainder loop: handle n % 4 elements
    # --------------------------------------------------------
.inner_scl_loop:
    cmp     %r11, %rbx                  # R11 = n*8 (full row size)
    jge     .end_inner_scl

    vmovsd  (%rax,%rbx), %xmm1          # A[i][j]
    vmovsd  (%rcx,%rbx), %xmm2          # y_1[j]
    vmovsd  (%rdx,%rbx), %xmm3          # x2[j]

    # acc += A * y_1  (accumulate into low lane of YMM0)
    vmulsd  %xmm2, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm0, %xmm0

    # x2 += y_2[i] * A  (low lane of YMM4 holds y_2[i])
    vmulsd  %xmm4, %xmm1, %xmm5
    vaddsd  %xmm5, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdx,%rbx)

    add     $8, %rbx
    jmp     .inner_scl_loop
.end_inner_scl:

    # --------------------------------------------------------
    # Horizontal reduction of YMM0 -> scalar in XMM0
    # --------------------------------------------------------
    vextractf128 $1, %ymm0, %xmm5       # high 128 bits
    vaddpd  %xmm5, %xmm0, %xmm0         # add high to low
    vhaddpd %xmm0, %xmm0, %xmm0         # horizontal add: XMM0[0] = total sum

    # --------------------------------------------------------
    # x1[i] += reduced sum
    # --------------------------------------------------------
    vmovsd  (%rsi), %xmm1
    vaddsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, (%rsi)

    # --------------------------------------------------------
    # Advance to next row
    # --------------------------------------------------------
    add     %r11, %rax                  # next row of A (stride n*8)
    add     $8, %rsi                    # next x1 element
    add     $8, %rdi                    # next y_2 element

    dec     %r10                        # decrement outer counter
    jnz     .outer_loop

    # ------------------------------------------------------------
    # Epilogue: restore RBX and return
    # ------------------------------------------------------------
    pop     %rbx
    ret

.size mvt, .-mvt
