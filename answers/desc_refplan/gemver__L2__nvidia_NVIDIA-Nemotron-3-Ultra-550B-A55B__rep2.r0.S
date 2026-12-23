.globl gemver
.type gemver, @function
gemver:
    # ---------- prologue ----------
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $40, %rsp                 # 5 pushes = 40 bytes, keep stack 16-byte aligned

    # ---------- load stack arguments ----------
    movq    48(%rsp), %r10            # w
    movq    56(%rsp), %r11            # x
    movq    64(%rsp), %rbx            # y
    movq    72(%rsp), %r12            # z

    # ---------- register assignment ----------
    movq    %rdi, %r15                # n
    movq    %rsi, %r13                # A (will advance per row)
    # u1 in %rdx, v1 in %rcx, u2 in %r8, v2 in %r9
    # alpha in %xmm0, beta in %xmm1

    # broadcast alpha, beta to YMM registers
    vbroadcastsd  %xmm0, %ymm0        # ymm0 = alpha
    vbroadcastsd  %xmm1, %ymm1        # ymm1 = beta

    xorq    %r14, %r14                # row index = 0

# ============================================================
# Step 1: A = A + u1*v1^T + u2*v2^T
# ============================================================
.Lstep1_row:
    cmpq    %r15, %r14
    jge     .Lstep1_done

    # broadcast u1[i] and u2[i]
    vmovsd  (%rdx,%r14,8), %xmm2
    vbroadcastsd  %xmm2, %ymm2        # ymm2 = u1[i]
    vmovsd  (%r8,%r14,8), %xmm3
    vbroadcastsd  %xmm3, %ymm3        # ymm3 = u2[i]

    xorq    %rax, %rax                # column index = 0
.Lstep1_vec:
    leaq    (%rax,%rax,4), %rdx       # %rdx = 5*%rax? No, we need 8*%rax for byte offset.
    # Actually we can just use %rax as byte offset? Simpler: use %rax as element index, scale by 8 in addressing.
    cmpq    %r15, %rax
    jge     .Lstep1_row_next

    # vector loop: process 4 elements
    movq    %r15, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lstep1_scalar

    # load v1[rax:rax+4], v2[rax:rax+4]
    vmovupd (%rcx,%rax,8), %ymm4
    vmovupd (%r9,%rax,8), %ymm5

    # load A[row, rax:rax+4]
    vmovupd (%r13,%rax,8), %ymm6

    # compute u1[i]*v1 + u2[i]*v2
    vmulpd  %ymm4, %ymm2, %ymm4       # ymm4 = u1[i]*v1
    vmulpd  %ymm5, %ymm3, %ymm5       # ymm5 = u2[i]*v2
    vaddpd  %ymm5, %ymm4, %ymm4       # ymm4 = u1[i]*v1 + u2[i]*v2

    # add to A
    vaddpd  %ymm6, %ymm4, %ymm6
    vmovupd %ymm6, (%r13,%rax,8)

    addq    $4, %rax
    jmp     .Lstep1_vec

.Lstep1_scalar:
    cmpq    %r15, %rax
    jge     .Lstep1_row_next
    # scalar tail
    movsd   (%rcx,%rax,8), %xmm4
    mulsd   %xmm2, %xmm4
    movsd   (%r9,%rax,8), %xmm5
    mulsd   %xmm3, %xmm5
    addsd   %xmm5, %xmm4
    addsd   (%r13,%rax,8), %xmm4
    movsd   %xmm4, (%r13,%rax,8)
    incq    %rax
    jmp     .Lstep1_scalar

.Lstep1_row_next:
    addq    %r15, %r13                # advance A pointer by n elements (row-major)
    incq    %r14
    jmp     .Lstep1_row

.Lstep1_done:
    # r13 now points past the last row; reset to start of A for step 2
    movq    %rsi, %r13                # A base address

# ============================================================
# Step 2: x = x + beta * A^T * y
# ============================================================
    xorq    %r14, %r14                # row index = 0
.Lstep2_row:
    cmpq    %r15, %r14
    jge     .Lstep2_done

    # t = beta * y[r14] broadcast to ymm
    vmovsd  (%rbx,%r14,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2       # xmm2 = beta * y[r]
    vbroadcastsd  %xmm2, %ymm2        # ymm2 = t

    xorq    %rax, %rax                # column index = 0
.Lstep2_vec:
    cmpq    %r15, %rax
    jge     .Lstep2_row_next

    movq    %r15, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lstep2_scalar

    # load A[row, rax:rax+4]
    vmovupd (%r13,%rax,8), %ymm3
    # load x[rax:rax+4]
    vmovupd (%r11,%rax,8), %ymm4
    # x += t * A
    vmulpd  %ymm3, %ymm2, %ymm3
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rax,8)

    addq    $4, %rax
    jmp     .Lstep2_vec

.Lstep2_scalar:
    cmpq    %r15, %rax
    jge     .Lstep2_row_next
    movsd   (%r13,%rax,8), %xmm3
    mulsd   %xmm2, %xmm3
    addsd   (%r11,%rax,8), %xmm3
    movsd   %xmm3, (%r11,%rax,8)
    incq    %rax
    jmp     .Lstep2_scalar

.Lstep2_row_next:
    addq    %r15, %r13                # advance A pointer by n elements
    incq    %r14
    jmp     .Lstep2_row

.Lstep2_done:
    movq    %rsi, %r13                # reset A pointer

# ============================================================
# Step 3: x = x + z
# ============================================================
    xorq    %rax, %rax
.Lstep3_vec:
    cmpq    %r15, %rax
    jge     .Lstep3_done
    movq    %r15, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lstep3_scalar

    vmovupd (%r11,%rax,8), %ymm2
    vmovupd (%r12,%rax,8), %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    vmovupd %ymm2, (%r11,%rax,8)
    addq    $4, %rax
    jmp     .Lstep3_vec

.Lstep3_scalar:
    cmpq    %r15, %rax
    jge     .Lstep3_done
    movsd   (%r12,%rax,8), %xmm2
    addsd   (%r11,%rax,8), %xmm2
    movsd   %xmm2, (%r11,%rax,8)
    incq    %rax
    jmp     .Lstep3_scalar

.Lstep3_done:

# ============================================================
# Step 4: w = w + alpha * A * x
# ============================================================
    xorq    %r14, %r14                # row index = 0
.Lstep4_row:
    cmpq    %r15, %r14
    jge     .Lstep4_done

    vxorpd  %ymm3, %ymm3, %ymm3       # accumulator = 0
    xorq    %rax, %rax
.Lstep4_vec:
    cmpq    %r15, %rax
    jge     .Lstep4_reduce

    movq    %r15, %rdx
    subq    %rax, %rdx
    cmpq    $4, %rdx
    jl      .Lstep4_scalar

    vmovupd (%r13,%rax,8), %ymm4      # A[row, rax:rax+4]
    vmovupd (%r11,%rax,8), %ymm5      # x[rax:rax+4]
    vmulpd  %ymm4, %ymm5, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    addq    $4, %rax
    jmp     .Lstep4_vec

.Lstep4_scalar:
    cmpq    %r15, %rax
    jge     .Lstep4_reduce
    movsd   (%r13,%rax,8), %xmm4
    mulsd   (%r11,%rax,8), %xmm4
    addsd   %xmm4, %xmm3              # xmm3 is low 64 bits of ymm3
    incq    %rax
    jmp     .Lstep4_scalar

.Lstep4_reduce:
    # horizontal sum of ymm3 (4 doubles)
    vextractf128 $1, %ymm3, %xmm4     # high 128 bits
    vaddpd  %xmm4, %xmm3, %xmm3       # add high to low
    vhaddpd %xmm3, %xmm3, %xmm3       # hadd within low 128: [a+b, c+d]
    vhaddpd %xmm3, %xmm3, %xmm3       # hadd again: [a+b+c+d, ...]
    # now xmm3[0] = dot product
    vmulsd  %xmm0, %xmm3, %xmm3       # multiply by alpha
    addsd   (%r10,%r14,8), %xmm3      # add w[i]
    movsd   %xmm3, (%r10,%r14,8)      # store w[i]

    addq    %r15, %r13                # next row of A
    incq    %r14
    jmp     .Lstep4_row

.Lstep4_done:

# ---------- epilogue ----------
    vzeroupper
    addq    $40, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

.size gemver, .-gemver
