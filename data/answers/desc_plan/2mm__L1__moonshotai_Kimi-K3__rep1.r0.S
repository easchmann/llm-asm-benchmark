# ---------------------------------------------------------------------------
# mm2:  tmp = alpha * A * B ;  D = beta * D + tmp * C
#
# System V AMD64 arguments:
#   rdi = ni, rsi = nj, rdx = nk, rcx = nl
#   xmm0 = alpha, xmm1 = beta
#   r8 = tmp, r9 = A
#   stack at entry: [rsp+8]=B, [rsp+16]=C, [rsp+24]=D
#
# All matrices row-major, element size 8.  Uses AVX/AVX2 only (plus SSE2
# scalar code in VEX form for the column tails).  Leaf function.
# ---------------------------------------------------------------------------

    .text
    .globl mm2
    .type  mm2, @function
mm2:
    push   %rbx
    push   %rbp
    push   %r12
    push   %r13
    push   %r14
    push   %r15
    push   %rcx                  # save nl at 0(%rsp)
                                 # after 7 pushes: B=64(%rsp) C=72(%rsp) D=80(%rsp)

    mov    64(%rsp), %rbx        # rbx = B
    lea    (,%rsi,8), %r15       # r15 = 8*nj  (B row stride / tmp row stride)
    lea    -128(%r15), %r12      # r12 = 8*nj-128 : 16-wide j-loop bound
    lea    -32(%r15), %r13       # r13 = 8*nj-32  :  4-wide j-loop bound
    vbroadcastsd %xmm0, %ymm6    # ymm6 = alpha x4
    vbroadcastsd %xmm1, %ymm7    # ymm7 = beta  x4

    # ======================= phase 1: tmp = alpha * A * B ==================
    # rdi=ni  rsi=nj  rdx=nk  rcx=tmprow  rbp=Arow  rbx=B(bas)  r8=tmp
    # r10=i   r11=j(byte off)   r14=k     rax=B walking row pointer
    mov    %r9, %rbp             # Arow   = A + i*nk*8   (advance by rdx*8)
    mov    %r8, %rcx             # tmprow = tmp + i*nj*8 (advance by rsi*8)
    xor    %r10d, %r10d          # i = 0
    test   %rdi, %rdi
    jz     .Lepilogue

.Lp1_i:
    xor    %r11d, %r11d          # j byte offset = 0

    # ---- 16 columns per iteration, ymm8..ymm11 accumulators ----
.Lp1_j16:
    cmp    %r12, %r11            # exit when r11 > 8*nj-128 (signed)
    jg     .Lp1_j16_done
    lea    (%rbx,%r11), %rax     # &B[0][j]
    vxorpd %ymm8, %ymm8, %ymm8
    vxorpd %ymm9, %ymm9, %ymm9
    vxorpd %ymm10, %ymm10, %ymm10
    vxorpd %ymm11, %ymm11, %ymm11
    xor    %r14d, %r14d          # k = 0
.Lp1_k16:
    vbroadcastsd (%rbp,%r14,8), %ymm4   # A[i][k] x4
    vmulpd (%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm8, %ymm8
    vmulpd 32(%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm9, %ymm9
    vmulpd 64(%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm10, %ymm10
    vmulpd 96(%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm11, %ymm11
    add    %r15, %rax            # next B row
    inc    %r14
    cmp    %rdx, %r14            # k < nk ?
    jb     .Lp1_k16
    vmulpd %ymm6, %ymm8, %ymm8
    vmulpd %ymm6, %ymm9, %ymm9
    vmulpd %ymm6, %ymm10, %ymm10
    vmulpd %ymm6, %ymm11, %ymm11
    vmovupd %ymm8, (%rcx,%r11)
    vmovupd %ymm9, 32(%rcx,%r11)
    vmovupd %ymm10, 64(%rcx,%r11)
    vmovupd %ymm11, 96(%rcx,%r11)
    add    $128, %r11
    jmp    .Lp1_j16
.Lp1_j16_done:

    # ---- 4 columns per iteration ----
.Lp1_j4:
    cmp    %r13, %r11            # exit when r11 > 8*nj-32 (signed)
    jg     .Lp1_j4_done
    lea    (%rbx,%r11), %rax
    vxorpd %ymm8, %ymm8, %ymm8
    xor    %r14d, %r14d
.Lp1_k4:
    vbroadcastsd (%rbp,%r14,8), %ymm4
    vmulpd (%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm8, %ymm8
    add    %r15, %rax
    inc    %r14
    cmp    %rdx, %r14
    jb     .Lp1_k4
    vmulpd %ymm6, %ymm8, %ymm8
    vmovupd %ymm8, (%rcx,%r11)
    add    $32, %r11
    jmp    .Lp1_j4
.Lp1_j4_done:

    # ---- scalar tail, 1 column per iteration ----
.Lp1_js:
    cmp    %r15, %r11            # exit when r11 >= 8*nj
    jae    .Lp1_js_done
    lea    (%rbx,%r11), %rax
    vxorpd %xmm2, %xmm2, %xmm2   # acc = 0
    xor    %r14d, %r14d
.Lp1_ks:
    vmovsd (%rbp,%r14,8), %xmm3  # A[i][k]
    vmulsd (%rax), %xmm3, %xmm3  # * B[k][j]
    vaddsd %xmm3, %xmm2, %xmm2
    add    %r15, %rax
    inc    %r14
    cmp    %rdx, %r14
    jb     .Lp1_ks
    vmulsd %xmm0, %xmm2, %xmm2   # * alpha
    vmovsd %xmm2, (%rcx,%r11)
    add    $8, %r11
    jmp    .Lp1_js
.Lp1_js_done:

    lea    (%rbp,%rdx,8), %rbp   # Arow   += nk*8
    lea    (%rcx,%rsi,8), %rcx   # tmprow += nj*8
    inc    %r10
    cmp    %rdi, %r10            # i < ni ?
    jb     .Lp1_i

    # ============== phase 2: D = beta * D + tmp * C ========================
    # rdx=8*nl  r12=C  r13=D  r15=8*nl-128  r9=8*nl-32  rbp=tmprow  rbx=Drow
    # r10=i   r11=j(byte off)   r14=k(over nj)   rax=C walking row pointer
    mov    0(%rsp), %rdx         # nl
    shl    $3, %rdx              # 8*nl : C row stride = D row stride
    lea    -128(%rdx), %r15      # 16-wide bound
    lea    -32(%rdx), %r9        # 4-wide bound (A base is dead)
    mov    72(%rsp), %r12        # C
    mov    80(%rsp), %r13        # D
    mov    %r8, %rbp             # tmprow = tmp + i*nj*8 (advance by rsi*8)
    mov    %r13, %rbx            # Drow   = D + i*nl*8   (advance by rdx)
    xor    %r10d, %r10d

.Lp2_i:
    xor    %r11d, %r11d

    # ---- 16 columns per iteration ----
.Lp2_j16:
    cmp    %r15, %r11            # exit when r11 > 8*nl-128 (signed)
    jg     .Lp2_j16_done
    vmovupd (%rbx,%r11), %ymm8   # acc = beta * D[i][j..j+15]
    vmulpd %ymm7, %ymm8, %ymm8
    vmovupd 32(%rbx,%r11), %ymm9
    vmulpd %ymm7, %ymm9, %ymm9
    vmovupd 64(%rbx,%r11), %ymm10
    vmulpd %ymm7, %ymm10, %ymm10
    vmovupd 96(%rbx,%r11), %ymm11
    vmulpd %ymm7, %ymm11, %ymm11
    lea    (%r12,%r11), %rax     # &C[0][j]
    xor    %r14d, %r14d          # k = 0
.Lp2_k16:
    vbroadcastsd (%rbp,%r14,8), %ymm4   # tmp[i][k] x4
    vmulpd (%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm8, %ymm8
    vmulpd 32(%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm9, %ymm9
    vmulpd 64(%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm10, %ymm10
    vmulpd 96(%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm11, %ymm11
    add    %rdx, %rax            # next C row
    inc    %r14
    cmp    %rsi, %r14            # k < nj ?
    jb     .Lp2_k16
    vmovupd %ymm8, (%rbx,%r11)
    vmovupd %ymm9, 32(%rbx,%r11)
    vmovupd %ymm10, 64(%rbx,%r11)
    vmovupd %ymm11, 96(%rbx,%r11)
    add    $128, %r11
    jmp    .Lp2_j16
.Lp2_j16_done:

    # ---- 4 columns per iteration ----
.Lp2_j4:
    cmp    %r9, %r11             # exit when r11 > 8*nl-32 (signed)
    jg     .Lp2_j4_done
    vmovupd (%rbx,%r11), %ymm8
    vmulpd %ymm7, %ymm8, %ymm8
    lea    (%r12,%r11), %rax
    xor    %r14d, %r14d
.Lp2_k4:
    vbroadcastsd (%rbp,%r14,8), %ymm4
    vmulpd (%rax), %ymm4, %ymm5
    vaddpd %ymm5, %ymm8, %ymm8
    add    %rdx, %rax
    inc    %r14
    cmp    %rsi, %r14
    jb     .Lp2_k4
    vmovupd %ymm8, (%rbx,%r11)
    add    $32, %r11
    jmp    .Lp2_j4
.Lp2_j4_done:

    # ---- scalar tail ----
.Lp2_js:
    cmp    %rdx, %r11            # exit when r11 >= 8*nl
    jae    .Lp2_js_done
    vmovsd (%rbx,%r11), %xmm2    # acc = D[i][j]
    vmulsd %xmm1, %xmm2, %xmm2   # acc = beta * D[i][j]
    lea    (%r12,%r11), %rax
    xor    %r14d, %r14d
.Lp2_ks:
    vmovsd (%rbp,%r14,8), %xmm3  # tmp[i][k]
    vmulsd (%rax), %xmm3, %xmm3  # * C[k][j]
    vaddsd %xmm3, %xmm2, %xmm2
    add    %rdx, %rax
    inc    %r14
    cmp    %rsi, %r14
    jb     .Lp2_ks
    vmovsd %xmm2, (%rbx,%r11)
    add    $8, %r11
    jmp    .Lp2_js
.Lp2_js_done:

    lea    (%rbp,%rsi,8), %rbp   # tmprow += nj*8
    add    %rdx, %rbx            # Drow   += nl*8
    inc    %r10
    cmp    %rdi, %r10
    jb     .Lp2_i

    # ============================ epilogue =================================
.Lepilogue:
    vzeroupper
    pop    %rcx                  # discard saved-nl slot
    pop    %r15
    pop    %r14
    pop    %r13
    pop    %r12
    pop    %rbp
    pop    %rbx
    ret
    .size mm2, .-mm2
    .section .note.GNU-stack,"",@progbits
