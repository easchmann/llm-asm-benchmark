.section .text
.globl gesummv
.type gesummv, @function
gesummv:
    # Save callee-saved registers
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save parameters to callee-saved registers
    mov     %rsi, %r12        # A
    mov     %rdx, %r13        # B
    mov     %rcx, %r14        # tmp
    mov     %r8,  %r15        # x
    # rdi = n, r9 = y
    # Save alpha, beta
    vmovapd %xmm0, %xmm2      # alpha
    vmovapd %xmm1, %xmm3      # beta

    # Compute stride = n * 8 (bytes)
    mov     %rdi, %rax
    shl     $3, %rax          # rax = n*8

    # ==================== First loop: tmp = A * x ====================
    mov     %rdi, %r10        # r10 = n (outer loop count)
    mov     %r12, %rsi        # rowA = A
    mov     %r14, %r8         # tmp_ptr = tmp
    # r15 = x (already)

Loop1_outer:
    test    %r10, %r10
    jz      Loop1_done

    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator
    vxorpd  %xmm7, %xmm7, %xmm7      # scalar accumulator

    # Vectorized inner loop (4 doubles per iteration)
    mov     %r10, %rcx
    shr     $2, %rcx                 # rcx = n/4
    xor     %r11, %r11               # byte offset = 0
    test    %rcx, %rcx
    jz      Loop1_scalar

Loop1_vec:
    vmovupd (%rsi,%r11), %ymm4       # load A row
    vmovupd (%r15,%r11), %ymm5       # load x
    vmulpd  %ymm5, %ymm4, %ymm4      # multiply
    vaddpd  %ymm4, %ymm0, %ymm0      # accumulate
    add     $32, %r11                # 4*8 = 32 bytes
    dec     %rcx
    jnz     Loop1_vec

Loop1_scalar:
    # Remainder loop
    mov     %r10, %rcx               # rcx = n
    mov     %r11, %rdx
    shr     $3, %rdx                 # processed elements = r11/8
    sub     %rdx, %rcx               # remaining elements
    test    %rcx, %rcx
    jz      Loop1_hsum
    mov     %r11, %rdx               # byte offset for scalar loop

Loop1_scalar_loop:
    vmovsd  (%rsi,%rdx), %xmm8       # A element
    vmovsd  (%r15,%rdx), %xmm9       # x element
    vmulsd  %xmm9, %xmm8, %xmm8      # product
    vaddsd  %xmm8, %xmm7, %xmm7      # scalar accumulate
    add     $8, %rdx
    dec     %rcx
    jnz     Loop1_scalar_loop

Loop1_hsum:
    # Horizontal sum of ymm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    # Add scalar accumulator
    vaddsd  %xmm7, %xmm0, %xmm0
    # Store to tmp
    vmovsd  %xmm0, (%r8)

    # Next row
    add     %rax, %rsi          # rowA += stride
    add     $8, %r8             # tmp_ptr += 8
    dec     %r10
    jnz     Loop1_outer

Loop1_done:

    # ==================== Second loop: y = alpha*tmp + beta*B*x ====================
    mov     %rdi, %r10        # r10 = n (outer loop count)
    mov     %r13, %rsi        # rowB = B
    mov     %r14, %r8         # tmp_ptr = tmp
    mov     %r9,  %rdx        # y_ptr = y
    # r15 = x
    # xmm2 = alpha, xmm3 = beta

Loop2_outer:
    test    %r10, %r10
    jz      Loop2_done

    vxorpd  %ymm0, %ymm0, %ymm0      # vector accumulator
    vxorpd  %xmm7, %xmm7, %xmm7      # scalar accumulator

    mov     %r10, %rcx
    shr     $2, %rcx                 # rcx = n/4
    xor     %r11, %r11               # byte offset = 0
    test    %rcx, %rcx
    jz      Loop2_scalar

Loop2_vec:
    vmovupd (%rsi,%r11), %ymm4       # load B row
    vmovupd (%r15,%r11), %ymm5       # load x
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm0, %ymm0
    add     $32, %r11
    dec     %rcx
    jnz     Loop2_vec

Loop2_scalar:
    mov     %r10, %rcx               # rcx = n
    mov     %r11, %r9
    shr     $3, %r9                  # processed elements
    sub     %r9, %rcx                # remaining
    test    %rcx, %rcx
    jz      Loop2_hsum
    # r11 already holds byte offset

Loop2_scalar_loop:
    vmovsd  (%rsi,%r11), %xmm8       # B element
    vmovsd  (%r15,%r11), %xmm9       # x element
    vmulsd  %xmm9, %xmm8, %xmm8
    vaddsd  %xmm8, %xmm7, %xmm7
    add     $8, %r11
    dec     %rcx
    jnz     Loop2_scalar_loop

Loop2_hsum:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vhaddpd %xmm0, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0      # xmm0 = sumB (B*x)

    # y = alpha*tmp + beta*sumB
    vmulsd  %xmm3, %xmm0, %xmm0      # beta * sumB
    vmovsd  (%r8), %xmm1             # tmp_val
    vmulsd  %xmm2, %xmm1, %xmm1      # alpha * tmp_val
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rdx)            # store y

    # Next row
    add     %rax, %rsi          # rowB += stride
    add     $8, %r8             # tmp_ptr += 8
    add     $8, %rdx            # y_ptr += 8
    dec     %r10
    jnz     Loop2_outer

Loop2_done:

    # Restore callee-saved registers
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    ret

.size gesummv, .-gesummv
