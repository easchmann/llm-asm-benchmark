    .text
    .globl gemver

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)

gemver:
    pushq %rbx
    pushq %rbp
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Load stack arguments (after 6 pushes, rsp has been adjusted)
    # At entry, stack layout (after pushes):
    #   rsp     -> saved r15
    #   rsp+8   -> saved r14
    #   rsp+16  -> saved r13
    #   rsp+24  -> saved r12
    #   rsp+32  -> saved rbp
    #   rsp+40  -> saved rbx
    #   rsp+48  -> return address
    #   rsp+56  -> u2
    #   rsp+64  -> v2
    #   rsp+72  -> w
    #   rsp+80  -> x
    #   rsp+88  -> y
    #   rsp+96  -> z
    movq  56(%rsp), %r10      # u2
    movq  64(%rsp), %r11      # v2
    movq  72(%rsp), %r12      # w
    movq  80(%rsp), %r13      # x
    movq  88(%rsp), %r14      # y
    movq  96(%rsp), %r15      # z

    # Move alpha and beta to persistent registers
    vmovapd %xmm0, %xmm8      # alpha
    vmovapd %xmm1, %xmm9      # beta

    # Save n in rbp
    movq %rdi, %rbp

    # ================= Phase 1: Update A =================
    xorq %rbx, %rbx           # i = 0
.L_phase1_outer:
    cmpq %rbp, %rbx
    jge .L_phase1_done

    movq %rbx, %rax
    imulq %rbp, %rax          # rax = i*n

    # Load u1[i], u2[i]
    leaq (%r8,%rbx,8), %rsi   # &u1[i]
    vmovsd (%rsi), %xmm10     # u1[i]
    leaq (%r10,%rbx,8), %rsi  # &u2[i]
    vmovsd (%rsi), %xmm11     # u2[i]

    leaq (%rcx,%rax,8), %rdi  # A_row = A + i*n*8

    xorq %rsi, %rsi           # j = 0
.L_phase1_inner:
    cmpq %rbp, %rsi
    jge .L_phase1_next_i

    movq %rbp, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jl .L_phase1_scalar

    # Vector path (4 elements)
    leaq (%r9,%rsi,8), %rax   # &v1[j]
    vmovupd (%rax), %ymm0     # v1[j..j+3]
    leaq (%r11,%rsi,8), %rax  # &v2[j]
    vmovupd (%rax), %ymm1     # v2[j..j+3]

    vbroadcastsd %xmm10, %ymm2
    vbroadcastsd %xmm11, %ymm3

    vmulpd %ymm0, %ymm2, %ymm4
    vmulpd %ymm1, %ymm3, %ymm5
    vaddpd %ymm4, %ymm5, %ymm6

    leaq (%rdi,%rsi,8), %rax
    vmovupd (%rax), %ymm7
    vaddpd %ymm6, %ymm7, %ymm7
    vmovupd %ymm7, (%rax)

    addq $4, %rsi
    jmp .L_phase1_inner

.L_phase1_scalar:
    leaq (%r9,%rsi,8), %rax
    vmovsd (%rax), %xmm0
    leaq (%r11,%rsi,8), %rax
    vmovsd (%rax), %xmm1

    vmulsd %xmm10, %xmm0, %xmm0
    vmulsd %xmm11, %xmm1, %xmm1
    vaddsd %xmm0, %xmm1, %xmm0

    leaq (%rdi,%rsi,8), %rax
    vmovsd (%rax), %xmm1
    vaddsd %xmm0, %xmm1, %xmm1
    vmovsd %xmm1, (%rax)

    incq %rsi
    jmp .L_phase1_inner

.L_phase1_next_i:
    incq %rbx
    jmp .L_phase1_outer

.L_phase1_done:
    # ================= Phase 2: x += beta * A^T * y =================
    xorq %rbx, %rbx           # i = 0
.L_phase2_outer:
    cmpq %rbp, %rbx
    jge .L_phase2_done

    leaq (%r13,%rbx,8), %rax
    vmovsd (%rax), %xmm10     # current x[i]

    xorq %rsi, %rsi           # j = 0
.L_phase2_inner:
    cmpq %rbp, %rsi
    jge .L_phase2_next_i

    movq %rsi, %rax
    imulq %rbp, %rax          # j*n
    addq %rbx, %rax           # j*n + i
    leaq (%rcx,%rax,8), %rdi  # &A[j*n+i]

    vmovsd (%rdi), %xmm0      # A[j*n+i]
    leaq (%r14,%rsi,8), %rdi  # &y[j]
    vmovsd (%rdi), %xmm1      # y[j]

    vmulsd %xmm0, %xmm1, %xmm0
    vmulsd %xmm9, %xmm0, %xmm0
    vaddsd %xmm10, %xmm0, %xmm10

    incq %rsi
    jmp .L_phase2_inner

.L_phase2_next_i:
    leaq (%r13,%rbx,8), %rax
    vmovsd %xmm10, (%rax)
    incq %rbx
    jmp .L_phase2_outer

.L_phase2_done:
    # ================= Phase 3: x += z =================
    xorq %rbx, %rbx
    movq %rbp, %rax
    subq $4, %rax
    cmpq %rax, %rbx
    jge .L_phase3_tail

.L_phase3_vec:
    leaq (%r13,%rbx,8), %rdi
    vmovupd (%rdi), %ymm0
    leaq (%r15,%rbx,8), %rsi
    vmovupd (%rsi), %ymm1
    vaddpd %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%rdi)

    addq $4, %rbx
    movq %rbp, %rax
    subq $4, %rax
    cmpq %rax, %rbx
    jl .L_phase3_vec

.L_phase3_tail:
    cmpq %rbp, %rbx
    jge .L_phase3_done
    leaq (%r13,%rbx,8), %rdi
    vmovsd (%rdi), %xmm0
    leaq (%r15,%rbx,8), %rsi
    vmovsd (%rsi), %xmm1
    vaddsd %xmm1, %xmm0, %xmm0
    vmovsd %xmm0, (%rdi)
    incq %rbx
    jmp .L_phase3_tail

.L_phase3_done:
    # ================= Phase 4: w += alpha * A * x =================
    xorq %rbx, %rbx           # i = 0
.L_phase4_outer:
    cmpq %rbp, %rbx
    jge .L_phase4_done

    leaq (%r12,%rbx,8), %rax
    vmovsd (%rax), %xmm10     # w[i] accumulator

    movq %rbx, %rax
    imulq %rbp, %rax
    leaq (%rcx,%rax,8), %rdi  # A_row

    xorq %rsi, %rsi           # j = 0
.L_phase4_inner:
    cmpq %rbp, %rsi
    jge .L_phase4_next_i

    movq %rbp, %rdx
    subq %rsi, %rdx
    cmpq $4, %rdx
    jl .L_phase4_scalar

    # Vector path
    leaq (%rdi,%rsi,8), %rax
    vmovupd (%rax), %ymm0     # A[i*n+j..j+3]
    leaq (%r13,%rsi,8), %rax
    vmovupd (%rax), %ymm1     # x[j..j+3]
    vbroadcastsd %xmm8, %ymm2 # alpha

    vmulpd %ymm1, %ymm0, %ymm3
    vmulpd %ymm2, %ymm3, %ymm3

    # Reduce ymm3 (4 doubles) to scalar and add to xmm10
    vhaddpd %ymm3, %ymm3, %ymm3
    vperm2f128 $1, %ymm3, %ymm3, %ymm4
    vaddpd %ymm3, %ymm4, %ymm3
    # Extract scalar from low 64 bits of xmm3
    vmovq %xmm3, %rax         # get low 64 bits as integer
    vmovq %rax, %xmm11        # move back to XMM as double
    vaddsd %xmm11, %xmm10, %xmm10

    addq $4, %rsi
    jmp .L_phase4_inner

.L_phase4_scalar:
    leaq (%rdi,%rsi,8), %rax
    vmovsd (%rax), %xmm0      # A[i*n+j]
    leaq (%r13,%rsi,8), %rax
    vmovsd (%rax), %xmm1      # x[j]
    vmulsd %xmm8, %xmm0, %xmm0
    vmulsd %xmm1, %xmm0, %xmm0
    vaddsd %xmm0, %xmm10, %xmm10

    incq %rsi
    jmp .L_phase4_inner

.L_phase4_next_i:
    leaq (%r12,%rbx,8), %rax
    vmovsd %xmm10, (%rax)
    incq %rbx
    jmp .L_phase4_outer

.L_phase4_done:
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbp
    popq %rbx
    ret
