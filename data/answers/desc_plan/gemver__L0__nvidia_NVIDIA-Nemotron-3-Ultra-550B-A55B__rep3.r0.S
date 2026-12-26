.text
.globl gemver
.type gemver, @function

gemver:
    # Prologue: save callee-saved registers and set up frame pointer
    push    rbp
    mov     rbp, rsp
    push    rbx
    push    r12
    push    r15

    # Argument mapping (System V AMD64):
    # RDI = n, XMM0 = alpha, XMM1 = beta
    # RSI = A, RDX = u1, RCX = v1, R8 = u2, R9 = v2
    # [RBP+16] = w, [RBP+24] = x, [RBP+32] = y, [RBP+40] = z

    mov     r12, rdi            # R12 = n (loop bound)
    mov     r15, [rbp+24]       # R15 = x (used in phases 2,3,4)
    lea     r11, [r12*8]        # R11 = n8 = n * 8 (byte stride of a full row)
    mov     rbx, r12
    and     rbx, -4             # RBX = n_vec = n & ~3 (largest multiple of 4 <= n)
    vmovsd  xmm6, xmm0          # XMM6 = alpha (saved for phase 4)
    vmovsd  xmm7, xmm1          # XMM7 = beta  (saved for phase 2)

    # -------------------------------------------------------------------------
    # Phase 1: A[i,j] += u1[i]*v1[j] + u2[i]*v2[j]   (rank-2 update)
    # RSI=A, RDX=u1, RCX=v1, R8=u2, R9=v2
    # R10 = current row of A (A + i*n8)
    # RDI = i, RAX = j
    # -------------------------------------------------------------------------
    xor     rdi, rdi            # i = 0
    mov     r10, rsi            # A_row = A
.phase1_outer:
    # Broadcast u1[i] and u2[i] to full YMM registers
    vmovsd  xmm2, [rdx + rdi*8] # u1[i]
    vmovsd  xmm3, [r8  + rdi*8] # u2[i]
    vbroadcastsd ymm2, xmm2
    vbroadcastsd ymm3, xmm3

    xor     rax, rax            # j = 0
    test    rbx, rbx
    je      .phase1_scalar_loop

.phase1_inner_vec:
    vmovupd ymm0, [rcx + rax*8]     # v1[j:j+3]
    vmovupd ymm1, [r9  + rax*8]     # v2[j:j+3]
    vmulpd  ymm0, ymm0, ymm2        # u1[i]*v1
    vmulpd  ymm1, ymm1, ymm3        # u2[i]*v2
    vaddpd  ymm0, ymm0, ymm1        # u1*v1 + u2*v2
    vmovupd ymm1, [r10 + rax*8]     # load A[i,j:j+3]
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [r10 + rax*8], ymm1     # store
    add     rax, 4
    cmp     rax, rbx
    jl      .phase1_inner_vec

.phase1_scalar_loop:
    cmp     rax, r12
    jge     .phase1_outer_next
    vmovsd  xmm0, [rcx + rax*8]     # v1[j]
    vmovsd  xmm1, [r9  + rax*8]     # v2[j]
    vmulsd  xmm0, xmm0, xmm2        # u1[i]*v1[j]
    vmulsd  xmm1, xmm1, xmm3        # u2[i]*v2[j]
    vaddsd  xmm0, xmm0, xmm1
    vmovsd  xmm1, [r10 + rax*8]     # A[i,j]
    vaddsd  xmm1, xmm1, xmm0
    vmovsd  [r10 + rax*8], xmm1
    inc     rax
    jmp     .phase1_scalar_loop

.phase1_outer_next:
    add     r10, r11            # A_row += n8 (advance to next row)
    inc     rdi
    cmp     rdi, r12
    jl      .phase1_outer

    # -------------------------------------------------------------------------
    # Phase 2: x[i] += beta * sum_j A[j,i] * y[j]   (x += beta * A^T * y)
    # RSI = A, R15 = x, R10 = y (from stack)
    # RDI = j, RAX = i
    # YMM4 = broadcast beta, YMM5 = broadcast(beta * y[j])
    # -------------------------------------------------------------------------
    vbroadcastsd ymm4, xmm7         # YMM4 = beta (all lanes)
    mov     r10, [rbp+32]           # R10 = y
    xor     rdi, rdi                # j = 0
.phase2_outer:
    vmovsd  xmm0, [r10 + rdi*8]     # y[j]
    vbroadcastsd ymm5, xmm0         # broadcast y[j]
    vmulpd  ymm5, ymm5, ymm4        # YMM5 = beta * y[j] (all lanes)

    xor     rax, rax                # i = 0
    test    rbx, rbx
    je      .phase2_scalar_loop

.phase2_inner_vec:
    vmovupd ymm0, [rsi + rdi*r11 + rax*8]  # A[j, i:i+3] (contiguous in row j)
    vmulpd  ymm0, ymm0, ymm5
    vmovupd ymm1, [r15 + rax*8]            # x[i:i+3]
    vaddpd  ymm1, ymm1, ymm0
    vmovupd [r15 + rax*8], ymm1
    add     rax, 4
    cmp     rax, rbx
    jl      .phase2_inner_vec

.phase2_scalar_loop:
    cmp     rax, r12
    jge     .phase2_outer_next
    vmovsd  xmm0, [rsi + rdi*r11 + rax*8]  # A[j,i]
    vmulsd  xmm0, xmm0, xmm5               # scale * A[j,i] (xmm5 low = scale)
    vaddsd  xmm1, xmm0, [r15 + rax*8]      # x[i] + ...
    vmovsd  [r15 + rax*8], xmm1
    inc     rax
    jmp     .phase2_scalar_loop

.phase2_outer_next:
    inc     rdi
    cmp     rdi, r12
    jl      .phase2_outer

    # -------------------------------------------------------------------------
    # Phase 3: x[i] += z[i]   (vector addition)
    # R15 = x, R10 = z (from stack)
    # RAX = i
    # -------------------------------------------------------------------------
    mov     r10, [rbp+40]           # R10 = z
    xor     rax, rax
    test    rbx, rbx
    je      .phase3_scalar_loop

.phase3_inner_vec:
    vmovupd ymm0, [r15 + rax*8]
    vmovupd ymm1, [r10 + rax*8]
    vaddpd  ymm0, ymm0, ymm1
    vmovupd [r15 + rax*8], ymm0
    add     rax, 4
    cmp     rax, rbx
    jl      .phase3_inner_vec

.phase3_scalar_loop:
    cmp     rax, r12
    jge     .phase3_done
    vmovsd  xmm0, [r15 + rax*8]
    vaddsd  xmm0, xmm0, [r10 + rax*8]
    vmovsd  [r15 + rax*8], xmm0
    inc     rax
    jmp     .phase3_scalar_loop

.phase3_done:

    # -------------------------------------------------------------------------
    # Phase 4: w[i] += alpha * sum_j A[i,j] * x[j]   (w += alpha * A * x)
    # RSI = A, R15 = x, R10 = w (from stack), XMM6 = alpha
    # RDI = i, RAX = j
    # YMM0 = vector accumulator (4 partial sums), XMM3 = scalar accumulator
    # -------------------------------------------------------------------------
    mov     r10, [rbp+16]           # R10 = w
    xor     rdi, rdi                # i = 0
.phase4_outer:
    vxorpd  ymm0, ymm0, ymm0        # vector accumulator = 0
    vxorpd  xmm3, xmm3, xmm3        # scalar accumulator = 0

    xor     rax, rax                # j = 0
    test    rbx, rbx
    je      .phase4_scalar_loop

.phase4_inner_vec:
    vmovupd ymm1, [rsi + rdi*r11 + rax*8]  # A[i, j:j+3]
    vmovupd ymm2, [r15 + rax*8]            # x[j:j+3]
    vmulpd  ymm1, ymm1, ymm2
    vaddpd  ymm0, ymm0, ymm1
    add     rax, 4
    cmp     rax, rbx
    jl      .phase4_inner_vec

.phase4_scalar_loop:
    cmp     rax, r12
    jge     .phase4_reduce
    vmovsd  xmm0, [rsi + rdi*r11 + rax*8]  # A[i,j]
    vmulsd  xmm0, xmm0, [r15 + rax*8]      # * x[j]
    vaddsd  xmm3, xmm3, xmm0
    inc     rax
    jmp     .phase4_scalar_loop

.phase4_reduce:
    # Horizontal sum of 4 partial sums in YMM0
    vhaddpd ymm0, ymm0, ymm0        # pairwise add in each 128-bit lane -> [s0+s1, s2+s3, s0+s1, s2+s3]
    vhaddpd xmm0, xmm0, xmm0        # add the two doubles in low lane -> [sum, sum]
    vaddsd  xmm0, xmm0, xmm3        # add scalar remainder
    vmulsd  xmm0, xmm0, xmm6        # multiply by alpha
    vaddsd  xmm0, xmm0, [r10 + rdi*8]  # w[i] += ...
    vmovsd  [r10 + rdi*8], xmm0

    inc     rdi
    cmp     rdi, r12
    jl      .phase4_outer

    # -------------------------------------------------------------------------
    # Epilogue
    # -------------------------------------------------------------------------
    pop     r15
    pop     r12
    pop     rbx
    pop     rbp
    ret

.size gemver, .-gemver
