    .text
    .globl gemver
    .type gemver, @function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1,
#             const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Integer args: n=rdi, A=rsi, u1=rdx, v1=rcx, u2=r8, v2=r9
# Stack args (at entry, before any push): w=8(%rsp), x=16(%rsp), y=24(%rsp), z=32(%rsp)
# Float args: alpha=xmm0, beta=xmm1

gemver:
    push    %r12
    push    %r13
    # After 2 pushes (16 bytes) stack args shift by 24 bytes relative to rsp.
    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = A

    # ---------------- Phase 1: A += outer(u1,v1) + outer(u2,v2) ----------------
    xor     %rdi, %rdi          # i = 0
    mov     %r13, %rax          # rowptr = A
    lea     (,%r12,8), %rsi     # rowstep = n*8
.Lp1_outer:
    cmp     %r12, %rdi
    jge     .Lp1_done
    vmovsd  (%rdx,%rdi,8), %xmm2
    vbroadcastsd %xmm2, %ymm2
    vmovsd  (%r8,%rdi,8), %xmm3
    vbroadcastsd %xmm3, %ymm3
    xor     %r10, %r10
    mov     %r12, %r11
    sub     $3, %r11
.Lp1_vec:
    cmp     %r11, %r10
    jge     .Lp1_tail
    vmovupd (%rcx,%r10,8), %ymm4
    vmovupd (%r9,%r10,8), %ymm5
    vmulpd  %ymm2, %ymm4, %ymm4
    vmulpd  %ymm3, %ymm5, %ymm5
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd (%rax,%r10,8), %ymm6
    vaddpd  %ymm6, %ymm4, %ymm6
    vmovupd %ymm6, (%rax,%r10,8)
    add     $4, %r10
    jmp     .Lp1_vec
.Lp1_tail:
    cmp     %r12, %r10
    jge     .Lp1_inner_done
    vmovsd  (%rcx,%r10,8), %xmm4
    vmulsd  %xmm2, %xmm4, %xmm4
    vmovsd  (%r9,%r10,8), %xmm5
    vmulsd  %xmm3, %xmm5, %xmm5
    vaddsd  %xmm5, %xmm4, %xmm4
    vmovsd  (%rax,%r10,8), %xmm6
    vaddsd  %xmm6, %xmm4, %xmm6
    vmovsd  %xmm6, (%rax,%r10,8)
    inc     %r10
    jmp     .Lp1_tail
.Lp1_inner_done:
    add     %rsi, %rax
    inc     %rdi
    jmp     .Lp1_outer
.Lp1_done:

    # ---------------- Phase 2: x += beta * A^T * y ; x += z ----------------
    mov     32(%rsp), %r9       # x
    mov     40(%rsp), %r8       # y
    xor     %rdi, %rdi          # i = 0
    mov     %r13, %rax          # rowptr = A
    lea     (,%r12,8), %rsi     # rowstep = n*8
.Lp2_outer:
    cmp     %r12, %rdi
    jge     .Lp2_loop1_done
    vmovsd  (%r8,%rdi,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2   # beta * y[i]
    vbroadcastsd %xmm2, %ymm2
    xor     %r10, %r10
    mov     %r12, %r11
    sub     $3, %r11
.Lp2_vec:
    cmp     %r11, %r10
    jge     .Lp2_tail
    vmovupd (%rax,%r10,8), %ymm3
    vmulpd  %ymm2, %ymm3, %ymm3
    vmovupd (%r9,%r10,8), %ymm4
    vaddpd  %ymm3, %ymm4, %ymm4
    vmovupd %ymm4, (%r9,%r10,8)
    add     $4, %r10
    jmp     .Lp2_vec
.Lp2_tail:
    cmp     %r12, %r10
    jge     .Lp2_inner_done
    vmovsd  (%rax,%r10,8), %xmm3
    vmulsd  %xmm2, %xmm3, %xmm3
    vmovsd  (%r9,%r10,8), %xmm4
    vaddsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r9,%r10,8)
    inc     %r10
    jmp     .Lp2_tail
.Lp2_inner_done:
    add     %rsi, %rax
    inc     %rdi
    jmp     .Lp2_outer
.Lp2_loop1_done:

    mov     48(%rsp), %r8       # z
    xor     %r10, %r10
    mov     %r12, %r11
    sub     $3, %r11
.Lp2z_vec:
    cmp     %r11, %r10
    jge     .Lp2z_tail
    vmovupd (%r9,%r10,8), %ymm3
    vmovupd (%r8,%r10,8), %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    vmovupd %ymm3, (%r9,%r10,8)
    add     $4, %r10
    jmp     .Lp2z_vec
.Lp2z_tail:
    cmp     %r12, %r10
    jge     .Lp2_done
    vmovsd  (%r9,%r10,8), %xmm3
    vmovsd  (%r8,%r10,8), %xmm4
    vaddsd  %xmm4, %xmm3, %xmm3
    vmovsd  %xmm3, (%r9,%r10,8)
    inc     %r10
    jmp     .Lp2z_tail
.Lp2_done:

    # ---------------- Phase 3: w += alpha * A * x ----------------
    mov     24(%rsp), %r8       # w
    xor     %rdi, %rdi          # i = 0
    mov     %r13, %rax          # rowptr = A
    # rsi still holds rowstep = n*8 from phase 2
.Lp3_outer:
    cmp     %r12, %rdi
    jge     .Lp3_done
    vxorpd  %ymm2, %ymm2, %ymm2   # accumulator = 0
    xor     %r10, %r10
    mov     %r12, %r11
    sub     $3, %r11
.Lp3_vec:
    cmp     %r11, %r10
    jge     .Lp3_tail_start
    vmovupd (%rax,%r10,8), %ymm3
    vmovupd (%r9,%r10,8), %ymm4
    vmulpd  %ymm4, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     $4, %r10
    jmp     .Lp3_vec
.Lp3_tail_start:
    vextractf128 $1, %ymm2, %xmm3
    vaddpd  %xmm3, %xmm2, %xmm2
    vhaddpd %xmm2, %xmm2, %xmm2
.Lp3_tail:
    cmp     %r12, %r10
    jge     .Lp3_tail_done
    vmovsd  (%rax,%r10,8), %xmm3
    vmovsd  (%r9,%r10,8), %xmm4
    vmulsd  %xmm4, %xmm3, %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    inc     %r10
    jmp     .Lp3_tail
.Lp3_tail_done:
    vmulsd  %xmm0, %xmm2, %xmm2   # alpha * sum
    vmovsd  (%r8,%rdi,8), %xmm3
    vaddsd  %xmm3, %xmm2, %xmm2
    vmovsd  %xmm2, (%r8,%rdi,8)
    add     %rsi, %rax
    inc     %rdi
    jmp     .Lp3_outer
.Lp3_done:

    pop     %r13
    pop     %r12
    vzeroupper
    ret

    .size gemver, .-gemver
