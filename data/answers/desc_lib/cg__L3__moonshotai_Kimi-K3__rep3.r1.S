    .text
    .globl  cg
    .type   cg, @function

# double cg(long nx, long ny, long nz, long iters,
#           const double *b, double *x, double *work)
#   rdi = nx, rsi = ny, rdx = nz, rcx = iters, r8 = b, r9 = x
#   work at 8(%rsp) on entry
#
# work layout: r = work[0..n), p = work[n..2n), Ap = work[2n..3n)
#
# Frame slots (after 6 pushes + sub $96):
#    0(%rsp)  nx
#    8(%rsp)  ny
#   16(%rsp)  nz
#   24(%rsp)  iters remaining
#   32(%rsp)  rho
#   40(%rsp)  Ap pointer
#   64(%rsp)  scratch for broadcast of alpha / beta
#
# Registers in cg body:
#   rbx = n = nx*ny*nz, rbp = nynz = ny*nz
#   r12 = b, r13 = x, r14 = r, r15 = p

cg:
    pushq   %rbx
    pushq   %rbp
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $96, %rsp

    movq    %rdi, 0(%rsp)           # nx
    movq    %rsi, 8(%rsp)           # ny
    movq    %rdx, 16(%rsp)          # nz
    movq    %rcx, 24(%rsp)          # iters

    movq    %r9,  %r13              # x
    movq    %r8,  %r12              # b

    movq    %rsi, %rax
    imulq   %rdx, %rax              # ny*nz
    movq    %rax, %rbp              # nynz
    imulq   %rdi, %rax              # nx*ny*nz
    movq    %rax, %rbx              # n

    movq    152(%rsp), %r14         # work -> r
    leaq    (%r14,%rbx,8), %r15     # p
    leaq    (%r15,%rbx,8), %rax
    movq    %rax, 40(%rsp)          # Ap

    # ---- Ap = A * x ----
    movq    %r13, %rsi              # u = x
    movq    40(%rsp), %rdi          # out = Ap
    movq    0(%rsp), %rdx           # nx
    movq    8(%rsp), %rcx           # ny
    movq    16(%rsp), %r8           # nz
    movq    %rbp, %r9               # nynz
    call    .Lapply

    # ---- r = b - Ap ; p = r ; rho = r.r ----
    movq    %r12, %rdx              # b
    movq    40(%rsp), %rsi          # Ap
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm7, %xmm7, %xmm7
.Lir_v:
    cmpq    %rcx, %rax
    jge     .Lir_s
    vmovupd (%rdx,%rax,8), %ymm1
    vsubpd  (%rsi,%rax,8), %ymm1, %ymm1     # b - Ap
    vmovupd %ymm1, (%r14,%rax,8)            # r
    vmovupd %ymm1, (%r15,%rax,8)            # p
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lir_v
.Lir_s:
    cmpq    %rbx, %rax
    jge     .Lir_h
    vmovsd  (%rdx,%rax,8), %xmm1
    vsubsd  (%rsi,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r14,%rax,8)
    vmovsd  %xmm1, (%r15,%rax,8)
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm7, %xmm7
    addq    $1, %rax
    jmp     .Lir_s
.Lir_h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0
    vmovsd  %xmm0, 32(%rsp)                 # rho

    # ================= main CG loop =================
.Liter:
    movq    24(%rsp), %rax
    testq   %rax, %rax
    je      .Ldone
    decq    %rax
    movq    %rax, 24(%rsp)

    # ---- Ap = A * p ----
    movq    %r15, %rsi              # u = p
    movq    40(%rsp), %rdi          # out = Ap
    movq    0(%rsp), %rdx           # nx
    movq    8(%rsp), %rcx           # ny
    movq    16(%rsp), %r8           # nz
    movq    %rbp, %r9               # nynz
    call    .Lapply

    # ---- pAp = p . Ap ----
    movq    %r15, %rdi
    movq    40(%rsp), %rsi
    movq    %rbx, %rdx
    call    .Ldot

    # alpha = rho / pAp
    vmovsd  32(%rsp), %xmm1
    vdivsd  %xmm0, %xmm1, %xmm1
    vmovsd  %xmm1, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm15

    # ---- x += alpha*p ; r -= alpha*Ap ; newrho = r.r ----
    movq    40(%rsp), %rdi          # Ap
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm7, %xmm7, %xmm7
.Lup_v:
    cmpq    %rcx, %rax
    jge     .Lup_s
    vmovupd (%r15,%rax,8), %ymm1    # p
    vmulpd  %ymm15, %ymm1, %ymm1    # alpha*p
    vaddpd  (%r13,%rax,8), %ymm1, %ymm2
    vmovupd %ymm2, (%r13,%rax,8)    # x += alpha*p
    vmovupd (%rdi,%rax,8), %ymm3    # Ap
    vmulpd  %ymm15, %ymm3, %ymm3    # alpha*Ap
    vmovupd (%r14,%rax,8), %ymm4    # r
    vsubpd  %ymm3, %ymm4, %ymm4     # r - alpha*Ap
    vmovupd %ymm4, (%r14,%rax,8)
    vmulpd  %ymm4, %ymm4, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0
    addq    $4, %rax
    jmp     .Lup_v
.Lup_s:
    cmpq    %rbx, %rax
    jge     .Lup_h
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  (%r13,%rax,8), %xmm1, %xmm2
    vmovsd  %xmm2, (%r13,%rax,8)
    vmovsd  (%rdi,%rax,8), %xmm3
    vmulsd  %xmm15, %xmm3, %xmm3
    vmovsd  (%r14,%rax,8), %xmm4
    vsubsd  %xmm3, %xmm4, %xmm4
    vmovsd  %xmm4, (%r14,%rax,8)
    vmulsd  %xmm4, %xmm4, %xmm3
    vaddsd  %xmm3, %xmm7, %xmm7
    addq    $1, %rax
    jmp     .Lup_s
.Lup_h:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    vaddsd  %xmm7, %xmm0, %xmm0             # newrho
    vmovsd  32(%rsp), %xmm1                 # old rho
    vdivsd  %xmm1, %xmm0, %xmm2             # beta = newrho / rho
    vmovsd  %xmm0, 32(%rsp)                 # rho = newrho
    vmovsd  %xmm2, 64(%rsp)
    vbroadcastsd 64(%rsp), %ymm15

    # ---- p = r + beta*p ----
    movq    %rbx, %rcx
    andq    $-4, %rcx
    xorl    %eax, %eax
.Lpu_v:
    cmpq    %rcx, %rax
    jge     .Lpu_s
    vmovupd (%r15,%rax,8), %ymm1
    vmulpd  %ymm15, %ymm1, %ymm1            # beta*p
    vaddpd  (%r14,%rax,8), %ymm1, %ymm1     # r + beta*p
    vmovupd %ymm1, (%r15,%rax,8)
    addq    $4, %rax
    jmp     .Lpu_v
.Lpu_s:
    cmpq    %rbx, %rax
    jge     .Liter
    vmovsd  (%r15,%rax,8), %xmm1
    vmulsd  %xmm15, %xmm1, %xmm1
    vaddsd  (%r14,%rax,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rax,8)
    addq    $1, %rax
    jmp     .Lpu_s

.Ldone:
    vmovsd  32(%rsp), %xmm0         # return final r.r
    vzeroupper
    addq    $96, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbp
    popq    %rbx
    ret
    .size   cg, .-cg

# ------------------------------------------------------------------
# .Lapply: out = A * u   (7-point Laplacian, out-of-grid counts as 0)
#   in : %rsi = u, %rdi = out
#        %rdx = nx, %rcx = ny, %r8 = nz, %r9 = nynz
#   out: clobbers rax, rcx, rdx, r8-r11, ymm1, ymm6
#        preserves rbx, rbp, r12-r15, rsi, rdi
# ------------------------------------------------------------------
.Lapply:
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    movq    %rdx, %rbx              # nx
    movq    %rcx, %r12              # ny
    movq    %r8, %r13               # nz
    movq    %r9, %r8                # nynz
    xorl    %r14d, %r14d            # i
    vbroadcastsd .Lsix(%rip), %ymm6
.La_i:
    cmpq    %rbx, %r14
    jge     .La_ret
    xorl    %r15d, %r15d            # j
.La_j:
    cmpq    %r12, %r15
    jge     .La_inext
    # row base element = i*nynz + j*nz
    movq    %r14, %rax
    imulq   %r8, %rax
    movq    %r15, %rcx
    imulq   %r13, %rcx
    addq    %rcx, %rax
    leaq    (%rsi,%rax,8), %rdx     # u row
    leaq    (%rdi,%rax,8), %r10     # out row

    # out[k] = 6*u[k], k = 0..nz-1
    movq    %r13, %rax
    movq    %rdx, %r11
    call    .Lset6
    # out[k] -= u[k+1], k = 0..nz-2
    leaq    -1(%r13), %rax
    leaq    8(%rdx), %r11
    call    .Lsub1
    # out[k] -= u[k-1], k = 1..nz-1
    leaq    -1(%r13), %rax
    movq    %rdx, %r11
    addq    $8, %r10
    call    .Lsub1
    subq    $8, %r10
    # j-1 neighbour: out[k] -= u[k-nz]
    testq   %r15, %r15
    je      .La_n1
    movq    %r13, %rax
    leaq    0(,%r13,8), %rcx
    movq    %rdx, %r11
    subq    %rcx, %r11
    call    .Lsub1
.La_n1:
    # j+1 neighbour: out[k] -= u[k+nz]
    leaq    1(%r15), %rax
    cmpq    %r12, %rax
    jge     .La_n2
    movq    %r13, %rax
    leaq    (%rdx,%r13,8), %r11
    call    .Lsub1
.La_n2:
    # i-1 neighbour: out[k] -= u[k-nynz]
    testq   %r14, %r14
    je      .La_n3
    movq    %r13, %rax
    leaq    0(,%r8,8), %rcx
    movq    %rdx, %r11
    subq    %rcx, %r11
    call    .Lsub1
.La_n3:
    # i+1 neighbour: out[k] -= u[k+nynz]
    leaq    1(%r14), %rax
    cmpq    %rbx, %rax
    jge     .La_n4
    movq    %r13, %rax
    leaq    (%rdx,%r8,8), %r11
    call    .Lsub1
.La_n4:
    incq    %r15
    jmp     .La_j
.La_inext:
    incq    %r14
    jmp     .La_i
.La_ret:
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    ret

# ------------------------------------------------------------------
# .Lset6: dst(%r10)[k] = 6 * src(%r11)[k], k in [0, %rax)
#   clobbers rcx, r9, ymm1 ; needs ymm6 = broadcast 6.0
# ------------------------------------------------------------------
.Lset6:
    xorl    %ecx, %ecx
.Ls6_v:
    leaq    4(%rcx), %r9
    cmpq    %rax, %r9
    jg      .Ls6_t
    vmulpd  (%r11,%rcx,8), %ymm6, %ymm1
    vmovupd %ymm1, (%r10,%rcx,8)
    movq    %r9, %rcx
    jmp     .Ls6_v
.Ls6_t:
    cmpq    %rax, %rcx
    jge     .Ls6_d
    vmulsd  (%r11,%rcx,8), %xmm6, %xmm1
    vmovsd  %xmm1, (%r10,%rcx,8)
    addq    $1, %rcx
    jmp     .Ls6_t
.Ls6_d:
    ret

# ------------------------------------------------------------------
# .Lsub1: dst(%r10)[k] -= src(%r11)[k], k in [0, %rax)
#   clobbers rcx, r9, ymm1
# ------------------------------------------------------------------
.Lsub1:
    xorl    %ecx, %ecx
.Lsb_v:
    leaq    4(%rcx), %r9
    cmpq    %rax, %r9
    jg      .Lsb_t
    vmovupd (%r10,%rcx,8), %ymm1
    vsubpd  (%r11,%rcx,8), %ymm1, %ymm1
    vmovupd %ymm1, (%r10,%rcx,8)
    movq    %r9, %rcx
    jmp     .Lsb_v
.Lsb_t:
    cmpq    %rax, %rcx
    jge     .Lsb_d
    vmovsd  (%r10,%rcx,8), %xmm1
    vsubsd  (%r11,%rcx,8), %xmm1, %xmm1
    vmovsd  %xmm1, (%r10,%rcx,8)
    addq    $1, %rcx
    jmp     .Lsb_t
.Lsb_d:
    ret

# ------------------------------------------------------------------
# .Ldot: %xmm0 = sum_{k<n} (%rdi)[k] * (%rsi)[k], n = %rdx
#   clobbers rax, rcx, xmm0-xmm2, ymm0, ymm2
# ------------------------------------------------------------------
.Ldot:
    vxorpd  %ymm0, %ymm0, %ymm0
    vxorpd  %xmm1, %xmm1, %xmm1
    xorl    %eax, %eax
.Ldt_v:
    leaq    4(%rax), %rcx
    cmpq    %rdx, %rcx
    jg      .Ldt_t
    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd  (%rsi,%rax,8), %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    movq    %rcx, %rax
    jmp     .Ldt_v
.Ldt_t:
    cmpq    %rdx, %rax
    jge     .Ldt_h
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  (%rsi,%rax,8), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    addq    $1, %rax
    jmp     .Ldt_t
.Ldt_h:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    vaddsd  %xmm1, %xmm0, %xmm0
    ret

    .section .rodata
    .align 8
.Lsix:
    .double 6.0
