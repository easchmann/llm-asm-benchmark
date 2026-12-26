# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# SysV AMD64 arguments:
#   rdi = n
#   xmm0 = alpha
#   xmm1 = beta
#   rsi = A
#   rdx = u1
#   rcx = v1
#   r8  = u2
#   r9  = v2
#   stack (relative to entry rsp): [rsp+8]=w, [rsp+16]=x, [rsp+24]=y, [rsp+32]=z

.text
.globl gemver
.type gemver,@function
gemver:
    pushq   %rbp
    movq    %rsp, %rbp          # frame pointer: args are now at fixed offsets from rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15

    movq    %rdi, %rbx          # n
    testq   %rbx, %rbx
    jle     .Lret

    # Original entry rsp = rbp + 8 (because pushq %rbp made rbp = entry_rsp - 8)
    # So entry stack args: w at entry_rsp+8, x at +16, y at +24, z at +32
    # i.e. at rbp+16, rbp+24, rbp+32, rbp+40
    movq    16(%rbp), %r10      # w
    movq    24(%rbp), %r11      # x
    movq    32(%rbp), %r12      # y
    movq    40(%rbp), %r13      # z

    movq    %rsi, %r14          # A

    vmovapd %xmm0, %xmm14       # alpha
    vmovapd %xmm1, %xmm15       # beta

    # Fixed registers for the rest of the function:
    #   rbx = n,  r14 = A
    #   rdx = u1, rcx = v1, r8 = u2, r9 = v2 (v2 reused later as tmp pointer)
    #   r10 = w,  r11 = x, r12 = y, r13 = z
    #   xmm14 = alpha, xmm15 = beta

    movq    %rbx, %rax
    andq    $-4, %rax           # rax = n rounded down to multiple of 4

    # ---------------- Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] ----------------
    xorq    %r15, %r15          # i = 0
.Ls1_row:
    cmpq    %rbx, %r15
    jge     .Ls1_done

    vbroadcastsd (%rdx,%r15,8), %ymm2   # u1[i]
    vbroadcastsd (%r8,%r15,8), %ymm3    # u2[i]

    movq    %r15, %rsi
    imulq   %rbx, %rsi
    leaq    (%r14,%rsi,8), %rdi         # rdi = &A[i][0]

    xorq    %rsi, %rsi
.Ls1_col_vec:
    cmpq    %rax, %rsi
    jge     .Ls1_col_tail
    vmovupd (%rcx,%rsi,8), %ymm4
    vmovupd (%r9,%rsi,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm6
    vmulpd  %ymm3, %ymm5, %ymm7
    vaddpd  %ymm6, %ymm7, %ymm6
    vmovupd (%rdi,%rsi,8), %ymm0
    vaddpd  %ymm0, %ymm6, %ymm0
    vmovupd %ymm0, (%rdi,%rsi,8)
    addq    $4, %rsi
    jmp     .Ls1_col_vec
.Ls1_col_tail:
    cmpq    %rbx, %rsi
    jge     .Ls1_col_done
    vmovsd  (%rcx,%rsi,8), %xmm4
    vmovsd  (%r9,%rsi,8), %xmm5
    vmulsd  %xmm2, %xmm4, %xmm6
    vmulsd  %xmm3, %xmm5, %xmm7
    vaddsd  %xmm6, %xmm7, %xmm6
    vmovsd  (%rdi,%rsi,8), %xmm0
    vaddsd  %xmm0, %xmm6, %xmm0
    vmovsd  %xmm0, (%rdi,%rsi,8)
    incq    %rsi
    jmp     .Ls1_col_tail
.Ls1_col_done:
    incq    %r15
    jmp     .Ls1_row
.Ls1_done:

    # ---------------- Step 2: x[i] += beta * sum_j A[j][i]*y[j] ----------------
    # Compute tmp[i] = sum_j A[j][i]*y[j] into a stack buffer, then x += beta*tmp.
    movq    %rsp, %r9            # save current rsp (v2 no longer needed) -> will restore from this
    movq    %rbx, %rdi
    leaq    0(,%rdi,8), %rdi     # rdi = n*8
    addq    $32, %rdi            # extra space for alignment slack
    subq    %rdi, %rsp
    andq    $-32, %rsp           # 32-byte align
    movq    %rsp, %r9            # r9 = tmp buffer pointer (reuse r9, v2 done being used)

    xorq    %rsi, %rsi
.Ls2_zero_vec:
    cmpq    %rax, %rsi
    jge     .Ls2_zero_tail
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Ls2_zero_vec
.Ls2_zero_tail:
    cmpq    %rbx, %rsi
    jge     .Ls2_zero_done
    vxorpd  %xmm0, %xmm0, %xmm0
    vmovsd  %xmm0, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Ls2_zero_tail
.Ls2_zero_done:

    xorq    %r15, %r15           # j = 0
.Ls2_row:
    cmpq    %rbx, %r15
    jge     .Ls2_rows_done

    vbroadcastsd (%r12,%r15,8), %ymm2    # y[j]

    movq    %r15, %rsi
    imulq   %rbx, %rsi
    leaq    (%r14,%rsi,8), %rdi          # rdi = &A[j][0]

    xorq    %rsi, %rsi
.Ls2_col_vec:
    cmpq    %rax, %rsi
    jge     .Ls2_col_tail
    vmovupd (%rdi,%rsi,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r9,%rsi,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm4
    vmovupd %ymm4, (%r9,%rsi,8)
    addq    $4, %rsi
    jmp     .Ls2_col_vec
.Ls2_col_tail:
    cmpq    %rbx, %rsi
    jge     .Ls2_col_done
    vmovsd  (%rdi,%rsi,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r9,%rsi,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm4
    vmovsd  %xmm4, (%r9,%rsi,8)
    incq    %rsi
    jmp     .Ls2_col_tail
.Ls2_col_done:
    incq    %r15
    jmp     .Ls2_row
.Ls2_rows_done:

    vbroadcastsd %xmm15, %ymm13          # beta broadcast (keep xmm15 scalar intact)
    xorq    %rsi, %rsi
.Ls2_upd_vec:
    cmpq    %rax, %rsi
    jge     .Ls2_upd_tail
    vmovupd (%r9,%rsi,8), %ymm0
    vmulpd  %ymm13, %ymm0, %ymm0
    vmovupd (%r11,%rsi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm1
    vmovupd %ymm1, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .Ls2_upd_vec
.Ls2_upd_tail:
    cmpq    %rbx, %rsi
    jge     .Ls2_upd_done
    vmovsd  (%r9,%rsi,8), %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  (%r11,%rsi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm1
    vmovsd  %xmm1, (%r11,%rsi,8)
    incq    %rsi
    jmp     .Ls2_upd_tail
.Ls2_upd_done:

    # restore stack pointer (frame below rbp area we used for tmp buffer)
    leaq    -40(%rbp), %rsp     # restore rsp to point right after our 5 pushes (rbx,r12,r13,r14,r15)

    # ---------------- Step 3: x[i] += z[i] ----------------
    xorq    %rsi, %rsi
.Ls3_vec:
    cmpq    %rax, %rsi
    jge     .Ls3_tail
    vmovupd (%r11,%rsi,8), %ymm0
    vmovupd (%r13,%rsi,8), %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    vmovupd %ymm0, (%r11,%rsi,8)
    addq    $4, %rsi
    jmp     .Ls3_vec
.Ls3_tail:
    cmpq    %rbx, %rsi
    jge     .Ls3_done
    vmovsd  (%r11,%rsi,8), %xmm0
    vmovsd  (%r13,%rsi,8), %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vmovsd  %xmm0, (%r11,%rsi,8)
    incq    %rsi
    jmp     .Ls3_tail
.Ls3_done:

    # ---------------- Step 4: w[i] += alpha * sum_j A[i][j]*x[j] ----------------
    vbroadcastsd %xmm14, %ymm14

    xorq    %r15, %r15
.Ls4_row:
    cmpq    %rbx, %r15
    jge     .Ls4_done

    movq    %r15, %rsi
    imulq   %rbx, %rsi
    leaq    (%r14,%rsi,8), %rdi

    vxorpd  %ymm2, %ymm2, %ymm2
    xorq    %rsi, %rsi
.Ls4_col_vec:
    cmpq    %rax, %rsi
    jge     .Ls4_hsum
    vmovupd (%rdi,%rsi,8), %ymm0
    vmovupd (%r11,%rsi,8), %ymm1
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm2, %ymm0, %ymm2
    addq    $4, %rsi
    jmp     .Ls4_col_vec
.Ls4_hsum:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Ls4_col_tail:
    cmpq    %rbx, %rsi
    jge     .Ls4_row_done
    vmovsd  (%rdi,%rsi,8), %xmm0
    vmovsd  (%r11,%rsi,8), %xmm1
    vmulsd  %xmm0, %xmm1, %xmm0
    vaddsd  %xmm2, %xmm0, %xmm2
    incq    %rsi
    jmp     .Ls4_col_tail
.Ls4_row_done:
    vmulsd  %xmm14, %xmm2, %xmm2
    vmovsd  (%r10,%r15,8), %xmm0
    vaddsd  %xmm0, %xmm2, %xmm0
    vmovsd  %xmm0, (%r10,%r15,8)
    incq    %r15
    jmp     .Ls4_row
.Ls4_done:

.Lret:
    leaq    -40(%rbp), %rsp     # ensure rsp matches state right after the 5 register pushes
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

.size gemver, .-gemver
