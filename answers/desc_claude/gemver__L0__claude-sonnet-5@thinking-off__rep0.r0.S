# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 calling convention:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   On entry (before any pushes), stack holds:
#     [rsp+8]  = w
#     [rsp+16] = x
#     [rsp+24] = y
#     [rsp+32] = z
#   (rsp+0 is the return address)
#
# Register plan after prologue (6 pushes: rbx, rbp, r12, r13, r14, r15):
#   r15 = n
#   r14 = A
#   r13 = u1
#   r12 = v1
#   rbx = u2
#   rbp = v2
#   (w, x, y, z loaded into newly pushed-safe regs: we reuse r8,r9,r10,r11 since
#    caller-saved regs r8,r9 args are no longer needed once copied out)
#
.text
.globl gemver
.type gemver, @function
gemver:
    testq   %rdi, %rdi
    jle     .Lret

    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    # After 6 pushes (48 bytes) plus the return address (8 bytes) already on stack
    # at entry, the caller's arguments are now at offset 56 from current rsp.
    movq    56(%rsp), %r10      # w
    movq    64(%rsp), %r11      # x
    movq    72(%rsp), %rax      # y
    movq    80(%rsp), %rbp      # z  (rbp temporarily; will move to a fixed slot below)

    # Now assign stable registers:
    movq    %rdi, %r15          # n
    movq    %rsi, %r14          # A
    movq    %rdx, %r13          # u1
    movq    %rcx, %r12          # v1
    movq    %r8,  %rbx          # u2
    # v2 currently in %r9 -- keep it there, it's not clobbered yet
    # w -> r10, x -> r11, y -> rax, z -> rbp  (as loaded above)
    # Move things to free up needed scratch registers:
    #   We need v2 (r9) preserved; keep as is.
    #   We need y (rax) preserved; move to a safer place since rax is caller-saved
    #   but we don't call anything, so it's fine to keep in rax throughout.
    #   z is in rbp - rbp is otherwise free now (we already saved/restored it), fine.

    # Save alpha/beta broadcast in ymm registers (callee-saved across our own loops,
    # since we don't call anything, and we won't clobber these ymm regs elsewhere)
    vmovddup %xmm0, %xmm8        # xmm8 = [alpha, alpha]
    vinsertf128 $1, %xmm8, %ymm8, %ymm8   # ymm8 = alpha broadcast x4
    vmovddup %xmm1, %xmm9        # xmm9 = [beta, beta]
    vinsertf128 $1, %xmm9, %ymm9, %ymm9   # ymm9 = beta broadcast x4

    # ============================================================
    # Step 1: for i in [0,n): for j in [0,n):
    #           A[i*n+j] += u1[i]*v1[j] + u2[i]*v2[j]
    # ============================================================
    xorq    %rcx, %rcx              # i = 0
.Ls1_i:
    cmpq    %r15, %rcx
    jge     .Ls1_done

    movsd   (%r13,%rcx,8), %xmm2    # u1[i]
    movsd   (%rbx,%rcx,8), %xmm3    # u2[i]
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # broadcast u1[i] x4
    vmovddup %xmm3, %xmm3
    vinsertf128 $1, %xmm3, %ymm3, %ymm3   # broadcast u2[i] x4

    movq    %rcx, %rdx
    imulq   %r15, %rdx
    leaq    (%r14,%rdx,8), %rsi     # rsi = &A[i*n]

    xorq    %rdx, %rdx              # j = 0
    movq    %r15, %rdi
    andq    $-4, %rdi               # n rounded down to multiple of 4

.Ls1_j_vec:
    cmpq    %rdi, %rdx
    jge     .Ls1_j_tail
    vmovupd (%rsi,%rdx,8), %ymm4         # A[i*n+j .. j+3]
    vmovupd (%r12,%rdx,8), %ymm5         # v1[j..j+3]
    vmovupd (%r9,%rdx,8), %ymm6          # v2[j..j+3]
    vmulpd  %ymm2, %ymm5, %ymm5          # u1[i]*v1[j]
    vmulpd  %ymm3, %ymm6, %ymm6          # u2[i]*v2[j]
    vaddpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm6, %ymm4, %ymm4
    vmovupd %ymm4, (%rsi,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls1_j_vec

.Ls1_j_tail:
    cmpq    %r15, %rdx
    jge     .Ls1_j_done
    movsd   (%rsi,%rdx,8), %xmm4
    movsd   (%r12,%rdx,8), %xmm5
    movsd   (%r9,%rdx,8), %xmm6
    mulsd   %xmm2, %xmm5
    mulsd   %xmm3, %xmm6
    addsd   %xmm5, %xmm4
    addsd   %xmm6, %xmm4
    movsd   %xmm4, (%rsi,%rdx,8)
    incq    %rdx
    jmp     .Ls1_j_tail

.Ls1_j_done:
    incq    %rcx
    jmp     .Ls1_i
.Ls1_done:

    # ============================================================
    # Step 2: for i in [0,n): for j in [0,n):
    #           x[i] += beta * A[j*n+i] * y[j]
    # Reorganize loop order (j outer, i inner) for contiguous access,
    # mathematically equivalent since x[i] accumulates sums over j.
    # ============================================================
    xorq    %rcx, %rcx              # j = 0
.Ls2_j:
    cmpq    %r15, %rcx
    jge     .Ls2_done

    movsd   (%rax,%rcx,8), %xmm2    # y[j]
    mulsd   %xmm1, %xmm2            # beta * y[j]   (xmm1 still holds beta scalar)
    vmovddup %xmm2, %xmm2
    vinsertf128 $1, %xmm2, %ymm2, %ymm2   # broadcast (beta*y[j]) x4

    movq    %rcx, %rdx
    imulq   %r15, %rdx
    leaq    (%r14,%rdx,8), %rsi     # rsi = &A[j*n]

    xorq    %rdx, %rdx              # i = 0
    movq    %r15, %rdi
    andq    $-4, %rdi

.Ls2_i_vec:
    cmpq    %rdi, %rdx
    jge     .Ls2_i_tail
    vmovupd (%r11,%rdx,8), %ymm4         # x[i..i+3]
    vmovupd (%rsi,%rdx,8), %ymm5         # A[j*n+i..i+3]
    vmulpd  %ymm2, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls2_i_vec

.Ls2_i_tail:
    cmpq    %r15, %rdx
    jge     .Ls2_i_done
    movsd   (%r11,%rdx,8), %xmm4
    movsd   (%rsi,%rdx,8), %xmm5
    mulsd   %xmm2, %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11,%rdx,8)
    incq    %rdx
    jmp     .Ls2_i_tail

.Ls2_i_done:
    incq    %rcx
    jmp     .Ls2_j
.Ls2_done:

    # ============================================================
    # Step 3: x[i] += z[i]
    # ============================================================
    xorq    %rdx, %rdx
    movq    %r15, %rdi
    andq    $-4, %rdi
.Ls3_vec:
    cmpq    %rdi, %rdx
    jge     .Ls3_tail
    vmovupd (%r11,%rdx,8), %ymm4
    vmovupd (%rbp,%rdx,8), %ymm5    # z[i..i+3]
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%r11,%rdx,8)
    addq    $4, %rdx
    jmp     .Ls3_vec
.Ls3_tail:
    cmpq    %r15, %rdx
    jge     .Ls3_done
    movsd   (%r11,%rdx,8), %xmm4
    movsd   (%rbp,%rdx,8), %xmm5
    addsd   %xmm5, %xmm4
    movsd   %xmm4, (%r11,%rdx,8)
    incq    %rdx
    jmp     .Ls3_tail
.Ls3_done:

    # ============================================================
    # Step 4: for i in [0,n): for j in [0,n):
    #           w[i] += alpha * A[i*n+j] * x[j]
    # ============================================================
    xorq    %rcx, %rcx              # i = 0
.Ls4_i:
    cmpq    %r15, %rcx
    jge     .Ls4_done

    movq    %rcx, %rdx
    imulq   %r15, %rdx
    leaq    (%r14,%rdx,8), %rsi     # rsi = &A[i*n]

    vxorpd  %ymm10, %ymm10, %ymm10  # accumulator (4 lanes)
    xorq    %rdx, %rdx              # j = 0
    movq    %r15, %rdi
    andq    $-4, %rdi

.Ls4_j_vec:
    cmpq    %rdi, %rdx
    jge     .Ls4_j_tail
    vmovupd (%rsi,%rdx,8), %ymm4         # A[i*n+j..j+3]
    vmovupd (%r11,%rdx,8), %ymm5         # x[j..j+3]
    vmulpd  %ymm4, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm10, %ymm10
    addq    $4, %rdx
    jmp     .Ls4_j_vec

.Ls4_j_tail:
    # horizontal sum of ymm10 into scalar xmm11, then continue scalar tail
    vextractf128 $1, %ymm10, %xmm12
    vaddpd  %xmm12, %xmm10, %xmm10      # sum pairs: [a0+a2, a1+a3]
    vhaddpd %xmm10, %xmm10, %xmm10      # sum lanes -> scalar in low64

    cmpq    %r15, %rdx
    jge     .Ls4_j_done2
.Ls4_j_scalar:
    cmpq    %r15, %rdx
    jge     .Ls4_j_done2
    movsd   (%rsi,%rdx,8), %xmm4
    movsd   (%r11,%rdx,8), %xmm5
    mulsd   %xmm5, %xmm4
    addsd   %xmm4, %xmm10
    incq    %rdx
    jmp     .Ls4_j_scalar

.Ls4_j_done2:
    # w[i] += alpha * sum
    mulsd   %xmm0, %xmm10               # xmm0 still holds alpha scalar
    movsd   (%r10,%rcx,8), %xmm4        # w[i]
    addsd   %xmm10, %xmm4
    movsd   %xmm4, (%r10,%rcx,8)

    incq    %rcx
    jmp     .Ls4_i
.Ls4_done:

    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
.Lret:
    ret
.size gemver, .-gemver
