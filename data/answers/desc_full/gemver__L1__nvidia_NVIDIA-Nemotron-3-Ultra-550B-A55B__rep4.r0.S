.text
.globl gemver
.type gemver, @function
.align 16

gemver:
    # Prologue: save callee-saved registers
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    # Save alpha and beta to non-volatile XMM registers (caller-saved but we preserve them)
    vmovsd  %xmm0, %xmm5          # alpha -> xmm5
    vmovsd  %xmm1, %xmm6          # beta  -> xmm6

    # Load stack arguments (after 6 pushes, original stack args are at 56,64,72,80(%rsp))
    movq    56(%rsp), %r8         # w
    movq    64(%rsp), %r9         # x
    movq    72(%rsp), %r10        # y
    movq    80(%rsp), %r11        # z

    # Move register arguments to callee-saved registers for safekeeping
    movq    %rdi, %r15            # n
    movq    %rsi, %r14            # A (base)
    movq    %rdx, %r12            # u1
    movq    %rcx, %rbx            # v1
    movq    %r8,  %r13            # u2  (but r8 now holds w, so we need to save u2 before overwriting r8)
    # Actually r8 was u2, but we just loaded w into r8. So we must save u2 from the original r8 before loading w.
    # Let's reorder: save u2, v2 first.
    # We have u2 in %r8 (original), v2 in %r9 (original). We'll move them to r13, rbp before loading stack args.
    # But we already pushed registers, so we can use the original registers before loading stack.
    # Let's fix: do the moves before loading stack args.

    # We'll restart the register allocation clearly:

    # After pushes, we have:
    # %rdi = n, %rsi = A, %rdx = u1, %rcx = v1, %r8 = u2, %r9 = v2
    # Save these to callee-saved:
    movq    %rdi, %r15            # n
    movq    %rsi, %r14            # A
    movq    %rdx, %r12            # u1
    movq    %rcx, %rbx            # v1
    movq    %r8,  %r13            # u2
    movq    %r9,  %rbp            # v2

    # Now load stack args (w, x, y, z) into volatile registers
    movq    56(%rsp), %r8         # w
    movq    64(%rsp), %r9         # x
    movq    72(%rsp), %r10        # y
    movq    80(%rsp), %r11        # z

    # Compute n8 = n * 8 (size of row in bytes)
    movq    %r15, %rsi
    shlq    $3, %rsi              # rsi = n8

    # ---------------------------------------------------------
    # Phase 1: A += u1*v1^T + u2*v2^T
    # ---------------------------------------------------------
    movq    %r15, %rcx
    andq    $-4, %rcx             # n_vec = n & ~3
    movq    %r14, %rdi            # row_ptr = A
    xorq    %rax, %rax            # i = 0

.p1_outer:
    # Load u1[i], u2[i] and broadcast
    vmovsd  (%r12, %rax, 8), %xmm0
    vmovsd  (%r13, %rax, 8), %xmm1
    vbroadcastsd %xmm0, %ymm0     # u1_i
    vbroadcastsd %xmm1, %ymm1     # u2_i

    xorq    %rdx, %rdx            # j = 0
.p1_inner_vec:
    vmovupd (%rbx, %rdx, 8), %ymm2    # v1[j:j+3]
    vmovupd (%rbp, %rdx, 8), %ymm3    # v2[j:j+3]
    vmulpd  %ymm0, %ymm2, %ymm2       # u1 * v1
    vmulpd  %ymm1, %ymm3, %ymm3       # u2 * v2
    vaddpd  %ymm3, %ymm2, %ymm2       # u1*v1 + u2*v2
    vmovupd (%rdi, %rdx, 8), %ymm4    # A[i][j:j+3]
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%rdi, %rdx, 8)
    addq    $4, %rdx
    cmpq    %rcx, %rdx
    jl      .p1_inner_vec

.p1_inner_scalar:
    cmpq    %r15, %rdx
    jge     .p1_outer_next
    vmovsd  (%rbx, %rdx, 8), %xmm2
    vmovsd  (%rbp, %rdx, 8), %xmm3
    vmulsd  %xmm0, %xmm2, %xmm2
    vmulsd  %xmm1, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  (%rdi, %rdx, 8), %xmm4
    vaddsd  %xmm2, %xmm4, %xmm4
    vmovsd  %xmm4, (%rdi, %rdx, 8)
    incq    %rdx
    jmp     .p1_inner_scalar

.p1_outer_next:
    addq    %rsi, %rdi            # row_ptr += n8
    incq    %rax
    cmpq    %r15, %rax
    jl      .p1_outer

    # ---------------------------------------------------------
    # Phase 2: x += beta * A^T * y  (implemented as x += beta * y[j] * row_j)
    # ---------------------------------------------------------
    movq    %r14, %rdi            # row_ptr = A
    xorq    %rax, %rax            # j = 0
    movq    %r15, %rcx
    andq    $-4, %rcx             # n_vec

.p2_outer:
    vmovsd  (%r10, %rax, 8), %xmm0    # y[j]
    vmulsd  %xmm6, %xmm0, %xmm0       # beta * y[j]  (beta in xmm6)
    vbroadcastsd %xmm0, %ymm0

    xorq    %rdx, %rdx            # i = 0
.p2_inner_vec:
    vmovupd (%rdi, %rdx, 8), %ymm1    # A[j][i:i+3]
    vmovupd (%r9,  %rdx, 8), %ymm2    # x[i:i+3]
    vfmadd231pd %ymm1, %ymm0, %ymm2   # x += scale * A_row
    vmovupd %ymm2, (%r9, %rdx, 8)
    addq    $4, %rdx
    cmpq    %rcx, %rdx
    jl      .p2_inner_vec

.p2_inner_scalar:
    cmpq    %r15, %rdx
    jge     .p2_outer_next
    vmovsd  (%rdi, %rdx, 8), %xmm1
    vmovsd  (%r9,  %rdx, 8), %xmm2
    vfmadd231sd %xmm1, %xmm0, %xmm2   # x += scale * A_ij
    vmovsd  %xmm2, (%r9, %rdx, 8)
    incq    %rdx
    jmp     .p2_inner_scalar

.p2_outer_next:
    addq    %rsi, %rdi            # row_ptr += n8
    incq    %rax
    cmpq    %r15, %rax
    jl      .p2_outer

    # ---------------------------------------------------------
    # Phase 3: x += z
    # ---------------------------------------------------------
    movq    %r15, %rcx
    andq    $-4, %rcx
    xorq    %rax, %rax
.p3_vec:
    vmovupd (%r9, %rax, 8), %ymm0   # x
    vmovupd (%r11, %rax, 8), %ymm1  # z
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r9, %rax, 8)
    addq    $4, %rax
    cmpq    %rcx, %rax
    jl      .p3_vec

.p3_scalar:
    cmpq    %r15, %rax
    jge     .p3_done
    vmovsd  (%r9, %rax, 8), %xmm0
    vmovsd  (%r11, %rax, 8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9, %rax, 8)
    incq    %rax
    jmp     .p3_scalar
.p3_done:

    # ---------------------------------------------------------
    # Phase 4: w += alpha * A * x
    # ---------------------------------------------------------
    movq    %r14, %rdi            # row_ptr = A
    xorq    %rax, %rax            # i = 0
    movq    %r15, %rcx
    andq    $-4, %rcx             # n_vec

.p4_outer:
    vxorpd  %ymm3, %ymm3, %ymm3   # sum = 0
    xorq    %rdx, %rdx            # j = 0
.p4_inner_vec:
    vmovupd (%rdi, %rdx, 8), %ymm1    # A[i][j:j+3]
    vmovupd (%r9,  %rdx, 8), %ymm2    # x[j:j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm3   # sum += A * x
    addq    $4, %rdx
    cmpq    %rcx, %rdx
    jl      .p4_inner_vec

.p4_inner_scalar:
    cmpq    %r15, %rdx
    jge     .p4_hsum
    vmovsd  (%rdi, %rdx, 8), %xmm1
    vmovsd  (%r9,  %rdx, 8), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm3   # accumulate in low element of ymm3
    incq    %rdx
    jmp     .p4_inner_scalar

.p4_hsum:
    # Horizontal sum of ymm3 (4 doubles)
    vextractf128 $1, %ymm3, %xmm4
    vaddpd  %xmm3, %xmm4, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    # xmm3[0] now holds the dot product
    vmulsd  %xmm5, %xmm3, %xmm3       # multiply by alpha (alpha in xmm5)
    vmovsd  (%r8, %rax, 8), %xmm4     # w[i]
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r8, %rax, 8)

    addq    %rsi, %rdi            # row_ptr += n8
    incq    %rax
    cmpq    %r15, %rax
    jl      .p4_outer

    # Epilogue
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret

.size gemver, .-gemver
