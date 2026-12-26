.section .text
.globl gemver
.type gemver, @function
gemver:
    # Prologue: save callee-saved registers
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # Save alpha and beta on stack
    sub     $16, %rsp
    vmovsd  %xmm0, (%rsp)       # alpha
    vmovsd  %xmm1, 8(%rsp)      # beta

    # Load stack arguments (w, x, y, z)
    mov     72(%rsp), %r15      # w
    mov     80(%rsp), %rbx      # x
    mov     88(%rsp), %r13      # y
    mov     96(%rsp), %r14      # z

    # n is in %rdi, save to callee-saved %r12
    mov     %rdi, %r12

    # Registers for pointers (already in registers per ABI):
    # %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2

    # Compute row_stride = n * 8
    mov     %r12, %r11
    shl     $3, %r11            # %r11 = n*8

    # Vector loop limit = n*8 - 32 (for 4 doubles)
    mov     %r11, %rbp
    sub     $32, %rbp

    # ============================================================
    # Step 1: A += u1*v1^T + u2*v2^T
    # ============================================================
    mov     %rsi, %r10          # row_ptr = A
    xor     %rdi, %rdi          # i = 0

.Lstep1_outer:
    cmp     %r12, %rdi
    jge     .Lstep1_done

    # Load u1[i] and u2[i], broadcast to YMM registers
    vmovsd  (%rdx), %xmm0
    vbroadcastsd %xmm0, %ymm0   # ymm0 = u1[i]
    vmovsd  (%r8), %xmm1
    vbroadcastsd %xmm1, %ymm1   # ymm1 = u2[i]

    xor     %rax, %rax          # j offset = 0

.Lstep1_inner_vec:
    cmp     %rbp, %rax
    jg      .Lstep1_inner_scalar

    vmovupd (%rcx, %rax), %ymm2     # v1[j:j+3]
    vmovupd (%r9, %rax), %ymm3      # v2[j:j+3]
    vmulpd  %ymm0, %ymm2, %ymm4     # u1_i * v1
    vmulpd  %ymm1, %ymm3, %ymm5     # u2_i * v2
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%r10, %rax), %ymm6     # A row
    vaddpd  %ymm4, %ymm6, %ymm6
    vmovupd %ymm6, (%r10, %rax)     # store updated A

    add     $32, %rax
    jmp     .Lstep1_inner_vec

.Lstep1_inner_scalar:
    cmp     %r11, %rax
    jge     .Lstep1_inner_done

    vmovsd  (%rcx, %rax), %xmm2
    vmovsd  (%r9, %rax), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm4
    vmulsd  %xmm1, %xmm3, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%r10, %rax), %xmm6
    vaddsd  %xmm4, %xmm6, %xmm6
    vmovsd  %xmm6, (%r10, %rax)

    add     $8, %rax
    jmp     .Lstep1_inner_scalar

.Lstep1_inner_done:
    add     $8, %rdx            # u1_ptr++
    add     $8, %r8             # u2_ptr++
    add     %r11, %r10          # row_ptr += row_stride
    inc     %rdi
    jmp     .Lstep1_outer

.Lstep1_done:

    # ============================================================
    # Step 2: x += beta * A^T * y + z
    # ============================================================
    vmovsd  8(%rsp), %xmm0      # load beta

    # Phase 2a: x += beta * A^T * y  (outer product over rows)
    mov     %rsi, %r10          # row_ptr = A
    xor     %rdi, %rdi          # j = 0

.Lstep2a_outer:
    cmp     %r12, %rdi
    jge     .Lstep2a_done

    vmovsd  (%r13, %rdi, 8), %xmm1   # y[j]
    vmulsd  %xmm0, %xmm1, %xmm1      # beta * y_j
    vbroadcastsd %xmm1, %ymm0        # broadcast

    xor     %rax, %rax

.Lstep2a_inner_vec:
    cmp     %rbp, %rax
    jg      .Lstep2a_inner_scalar

    vmovupd (%rbx, %rax), %ymm1      # x
    vmovupd (%r10, %rax), %ymm2      # A row
    vmulpd  %ymm0, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm1, %ymm1
    vmovupd %ymm1, (%rbx, %rax)

    add     $32, %rax
    jmp     .Lstep2a_inner_vec

.Lstep2a_inner_scalar:
    cmp     %r11, %rax
    jge     .Lstep2a_inner_done

    vmovsd  (%rbx, %rax), %xmm2      # x_i
    vmovsd  (%r10, %rax), %xmm3      # A_ji
    vmulsd  %xmm1, %xmm3, %xmm3      # beta_y_j * A_ji
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%rbx, %rax)

    add     $8, %rax
    jmp     .Lstep2a_inner_scalar

.Lstep2a_inner_done:
    add     %r11, %r10
    inc     %rdi
    jmp     .Lstep2a_outer

.Lstep2a_done:

    # Phase 2b: x += z
    xor     %rax, %rax

.Lstep2b_vec:
    cmp     %rbp, %rax
    jg      .Lstep2b_scalar

    vmovupd (%rbx, %rax), %ymm0
    vmovupd (%r14, %rax), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rbx, %rax)

    add     $32, %rax
    jmp     .Lstep2b_vec

.Lstep2b_scalar:
    cmp     %r11, %rax
    jge     .Lstep2b_done

    vmovsd  (%rbx, %rax), %xmm0
    vmovsd  (%r14, %rax), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%rbx, %rax)

    add     $8, %rax
    jmp     .Lstep2b_scalar

.Lstep2b_done:

    # ============================================================
    # Step 3: w += alpha * A * x
    # ============================================================
    vmovsd  (%rsp), %xmm2       # load alpha

    xor     %rdi, %rdi          # i = 0
    mov     %rsi, %r10          # row_ptr = A

.Lstep3_outer:
    cmp     %r12, %rdi
    jge     .Lstep3_done

    vxorpd  %ymm3, %ymm3, %ymm3   # vector accumulator
    vxorpd  %xmm4, %xmm4, %xmm4   # scalar accumulator
    xor     %rax, %rax

.Lstep3_inner_vec:
    cmp     %rbp, %rax
    jg      .Lstep3_inner_scalar

    vmovupd (%r10, %rax), %ymm0
    vmovupd (%rbx, %rax), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm3, %ymm3

    add     $32, %rax
    jmp     .Lstep3_inner_vec

.Lstep3_inner_scalar:
    cmp     %r11, %rax
    jge     .Lstep3_inner_done

    vmovsd  (%r10, %rax), %xmm0
    vmovsd  (%rbx, %rax), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm0, %xmm4, %xmm4

    add     $8, %rax
    jmp     .Lstep3_inner_scalar

.Lstep3_inner_done:
    # Horizontal reduction of ymm3 (sum of 4 lanes)
    vextractf128 $1, %ymm3, %xmm0
    vaddpd  %xmm0, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3   # sum in low 64 bits

    vaddsd  %xmm4, %xmm3, %xmm3   # add scalar remainder
    vmulsd  %xmm2, %xmm3, %xmm3   # multiply by alpha

    vmovsd  (%r15, %rdi, 8), %xmm0
    vaddsd  %xmm3, %xmm0, %xmm0
    vmovsd  %xmm0, (%r15, %rdi, 8)

    add     %r11, %r10
    inc     %rdi
    jmp     .Lstep3_outer

.Lstep3_done:

    # Epilogue
    add     $16, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

.size gemver, .-gemver
