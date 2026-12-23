# mm2: D = alpha * A * B * C + beta * D
# A: ni x nk, B: nk x nj, C: nj x nl, D: ni x nl, tmp: ni x nj
# All matrices row-major.
#
# SysV AMD64 calling convention:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack: B, C, D (in that order)

.text
.globl mm2
.type mm2, @function
mm2:
    # Grab stack-passed args (B, C, D) before adjusting rsp.
    movq 8(%rsp), %r10    # B
    movq 16(%rsp), %r11   # C
    movq 24(%rsp), %rax   # D

    subq $96, %rsp

    # Local frame layout (offsets from %rsp):
    #  0  ni
    #  8  nj
    # 16  nk
    # 24  nl
    # 32  tmp
    # 40  A
    # 48  B
    # 56  C
    # 64  D
    # 72  alpha
    # 80  beta
    movq %rdi, 0(%rsp)
    movq %rsi, 8(%rsp)
    movq %rdx, 16(%rsp)
    movq %rcx, 24(%rsp)
    movq %r8, 32(%rsp)
    movq %r9, 40(%rsp)
    movq %r10, 48(%rsp)
    movq %r11, 56(%rsp)
    movq %rax, 64(%rsp)
    movsd %xmm0, 72(%rsp)
    movsd %xmm1, 80(%rsp)

    # ---------------------------------------------------------
    # Phase 1: tmp = alpha * A * B   (tmp is ni x nj)
    # ---------------------------------------------------------
    xorq %r8, %r8               # i = 0
.L_outer1:
    cmpq 0(%rsp), %r8
    jge .L_outer1_end

    movq 16(%rsp), %rax          # nk
    imulq %r8, %rax              # rax = i*nk
    movq 40(%rsp), %r9           # A base
    leaq (%r9,%rax,8), %r9       # r9 = A row ptr (A + i*nk)

    movq 8(%rsp), %rax           # nj
    imulq %r8, %rax              # rax = i*nj
    movq 32(%rsp), %rsi          # tmp base
    leaq (%rsi,%rax,8), %rsi     # rsi = tmp row ptr (tmp + i*nj)

    xorq %r11, %r11              # j = 0
.L_inner1:
    cmpq 8(%rsp), %r11
    jge .L_inner1_end

    xorpd %xmm2, %xmm2           # sum = 0

    movq 48(%rsp), %rcx          # B base
    leaq (%rcx,%r11,8), %rcx     # Bptr = B + j  (points at B[0][j])
    movq 8(%rsp), %rdx           # nj
    shlq $3, %rdx                # stride = nj*8 bytes

    xorq %rax, %rax              # k = 0
.L_k1:
    cmpq 16(%rsp), %rax
    jge .L_k1_end
    movsd (%r9,%rax,8), %xmm3    # A[i][k]
    movsd (%rcx), %xmm4          # B[k][j]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq %rdx, %rcx              # advance to next row of B
    incq %rax
    jmp .L_k1
.L_k1_end:

    movsd 72(%rsp), %xmm5        # alpha
    mulsd %xmm5, %xmm2
    movsd %xmm2, (%rsi,%r11,8)   # tmp[i][j] = alpha * sum

    incq %r11
    jmp .L_inner1
.L_inner1_end:

    incq %r8
    jmp .L_outer1
.L_outer1_end:

    # ---------------------------------------------------------
    # Phase 2: D = tmp * C + beta * D   (D is ni x nl)
    # ---------------------------------------------------------
    xorq %r8, %r8                # i = 0
.L_outer2:
    cmpq 0(%rsp), %r8
    jge .L_outer2_end

    movq 8(%rsp), %rax            # nj
    imulq %r8, %rax               # rax = i*nj
    movq 32(%rsp), %r9            # tmp base
    leaq (%r9,%rax,8), %r9        # r9 = tmp row ptr

    movq 24(%rsp), %rax           # nl
    imulq %r8, %rax               # rax = i*nl
    movq 64(%rsp), %rsi           # D base
    leaq (%rsi,%rax,8), %rsi      # rsi = D row ptr

    xorq %r11, %r11               # l = 0
.L_inner2:
    cmpq 24(%rsp), %r11
    jge .L_inner2_end

    xorpd %xmm2, %xmm2            # sum = 0

    movq 56(%rsp), %rcx           # C base
    leaq (%rcx,%r11,8), %rcx      # Cptr = C + l (points at C[0][l])
    movq 24(%rsp), %rdx           # nl
    shlq $3, %rdx                 # stride = nl*8 bytes

    xorq %rax, %rax               # j = 0
.L_j2:
    cmpq 8(%rsp), %rax
    jge .L_j2_end
    movsd (%r9,%rax,8), %xmm3     # tmp[i][j]
    movsd (%rcx), %xmm4           # C[j][l]
    mulsd %xmm4, %xmm3
    addsd %xmm3, %xmm2
    addq %rdx, %rcx               # advance to next row of C
    incq %rax
    jmp .L_j2
.L_j2_end:

    movsd 80(%rsp), %xmm5         # beta
    movsd (%rsi,%r11,8), %xmm6    # D[i][l]
    mulsd %xmm5, %xmm6
    addsd %xmm6, %xmm2
    movsd %xmm2, (%rsi,%r11,8)    # D[i][l] = sum + beta*D[i][l]

    incq %r11
    jmp .L_inner2
.L_inner2_end:

    incq %r8
    jmp .L_outer2
.L_outer2_end:

    addq $96, %rsp
    ret

.size mm2, .-mm2
