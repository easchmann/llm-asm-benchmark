    .text
    .globl spmv
    .type spmv, @function

# SysV arg registers:
#   rdi: nrows
#   rsi: ncols
#   rdx: rowptr
#   rcx: col
#   r8 : val
#   r9 : x
#   8(%rsp): y

spmv:
    # Use aligned stack space for spills (we cannot push because we need 32B alignment for vmovapd).
    subq    $32, %rsp
    movq    %rbx, 0(%rsp)      # callee-saved
    movq    %rsi, 8(%rsp)      # save ncols, local 2
    movq    %rcx, 24(%rsp)     # save col, local 3

    testq   %rdi, %rdi
    jle     .Lret

    movq    32(%rsp), %rbx     # y (arg 8 at rsp+32 after our subq)
    vmovsd  .Lzero(%rip), %xmm15

    xorq    %r10, %r10         # row i
.Lrowloop:
    movq    %r10, %r11
    addq    %r10, %r11         # 2*i
    movq    (%rdx, %r11, 8), %r11   # r11 = rowptr[i]
    leaq    1(%r10), %r12
    movq    (%rdx, %r12, 8), %r12   # r12 = rowptr[i+1]
    movq    %r12, %r13
    subq    %r11, %r13         # r13 = end - beg (nnz in row)
    jle     .Lempty

    # kstart = beg (>=0); kcnt = end - beg (>0)
    xorpd   %xmm0, %xmm0       # acc
    xorpd   %xmm3, %xmm3       # acc2
    testq   %r13, %r13
    jle     .Lset0

    movq    %r13, %rax
    addq    %r11, %rax
    addq    %r11, %rax
    movq    24(%rsp), %rbp     # col base
    leaq    -16(%rbp, %rax, 8), %rbp

    cmpq    $32, %r13
    jl      .Ltail8

.Lbigloop:
    xorpd   %xmm2, %xmm2
    xorpd   %xmm4, %xmm4
    xorpd   %xmm5, %xmm5
    xorpd   %xmm6, %xmm6

.Lunroll8:
    # chunk 0
    vmovupd (%rcx, %r11, 8), %ymm8
    vcvttpd2dq %ymm8, %xmm12
    vmovapd (%r8, %r11, 8), %ymm10
    vmovupd 32(%rcx, %r11, 8), %ymm9
    vcvttpd2dq %ymm9, %xmm13
    vmovapd 32(%r8, %r11, 8), %ymm11
    vmovddup (%r9, %xmm12), %ymm14
    vmovddup 8(%r9, %xmm12), %ymm12
    vfmadd231pd %ymm10, %ymm14, %ymm2
    vfmadd231pd %ymm11, %ymm14, %ymm4
    vfmadd231pd %ymm10, %ymm12, %ymm5
    vfmadd231pd %ymm11, %ymm12, %ymm6

    # chunk 1
    vmovupd 64(%rcx, %r11, 8), %ymm8
    vcvttpd2dq %ymm8, %xmm12
    vmovapd 64(%r8, %r11, 8), %ymm10
    vmovupd 96(%rcx, %r11, 8), %ymm9
    vcvttpd2dq %ymm9, %xmm13
    vmovapd 96(%r8, %r11, 8), %ymm11
    vmovddup (%r9, %xmm12), %ymm14
    vmovddup 8(%r9, %xmm12), %ymm12
    vfmadd231pd %ymm10, %ymm14, %ymm2
    vfmadd231pd %ymm11, %ymm14, %ymm4
    vfmadd231pd %ymm10, %ymm12, %ymm5
    vfmadd231pd %ymm11, %ymm12, %ymm6

    # chunk 2
    vmovupd 128(%rcx, %r11, 8), %ymm8
    vcvttpd2dq %ymm8, %xmm12
    vmovapd 128(%r8, %r11, 8), %ymm10
    vmovupd 160(%rcx, %r11, 8), %ymm9
    vcvttpd2dq %ymm9, %xmm13
    vmovapd 160(%r8, %r11, 8), %ymm11
    vmovddup (%r9, %xmm12), %ymm14
    vmovddup 8(%r9, %xmm12), %ymm12
    vfmadd231pd %ymm10, %ymm14, %ymm2
    vfmadd231pd %ymm11, %ymm14, %ymm4
    vfmadd231pd %ymm10, %ymm12, %ymm5
    vfmadd231pd %ymm11, %ymm12, %ymm6

    # chunk 3
    vmovupd 192(%rcx, %r11, 8), %ymm8
    vcvttpd2dq %ymm8, %xmm12
    vmovapd 192(%r8, %r11, 8), %ymm10
    vmovupd 224(%rcx, %r11, 8), %ymm9
    vcvttpd2dq %ymm9, %xmm13
    vmovapd 224(%r8, %r11, 8), %ymm11
    vmovddup (%r9, %xmm12), %ymm14
    vmovddup 8(%r9, %xmm12), %ymm12
    vfmadd231pd %ymm10, %ymm14, %ymm2
    vfmadd231pd %ymm11, %ymm14, %ymm4
    vfmadd231pd %ymm10, %ymm12, %ymm5
    vfmadd231pd %ymm11, %ymm12, %ymm6

    addq    $32, %r11
    decq    %r13
    jnz     .Lunroll8
    addq    $32, %r13
.Lbigdone:
    vaddpd  %ymm2, %ymm4, %ymm2
    vaddpd  %ymm5, %ymm6, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2
    vextractf128 $1, %ymm2, %xmm4
    vaddpd  %xmm4, %xmm2, %xmm2
    vaddpd  %xmm3, %xmm2, %xmm3

    cmpq    $8, %r13
    jl      .Ltail1

.Ltail8:
    vmovupd (%rcx, %r11, 8), %ymm8
    vcvttpd2dq %ymm8, %xmm12
    vmovapd (%r8, %r11, 8), %ymm10
    vmovupd 32(%rcx, %r11, 8), %ymm9
    vcvttpd2dq %ymm9, %xmm13
    vmovapd 32(%r8, %r11, 8), %ymm11

    vmovddup (%r9, %xmm12), %ymm14
    vfmadd231pd %ymm10, %ymm14, %ymm0
    vmovddup 8(%r9, %xmm12), %ymm12
    vfmadd231pd %ymm10, %ymm12, %ymm3

    vmovddup (%r9, %xmm13), %ymm14
    vfmadd231pd %ymm11, %ymm14, %ymm0
    vmovddup 8(%r9, %xmm13), %ymm13
    vfmadd231pd %ymm11, %ymm13, %ymm3

    addq    $8, %r11
    subq    $8, %r13
    jge     .Ltail8

.Ltail1:
    vaddpd  %ymm3, %ymm0, %ymm0
    testq   %r13, %r13
    jle     .Lsca
.Lsing:
    vmovsd  (%r8, %r11, 8), %xmm2
    vmovsd  (%rcx, %r11, 8), %xmm4
    vcvttpd2dq %xmm4, %xmm12
    vmulsd  (%r9, %xmm12), %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    incq    %r11
    decq    %r13
    jnz     .Lsing
.Lsca:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vextracti128 $0, %ymm15, %xmm15
    vunpcklpd %xmm15, %xmm0, %xmm2
    vunpckhpd %xmm15, %xmm0, %xmm4
    vaddsd  %xmm2, %xmm4, %xmm0
    vmovsd  %xmm0, (%rbx, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrowloop
    jmp     .Lret

.Lempty:
    vmovsd  %xmm15, (%rbx, %r10, 8)
    incq    %r10
    cmpq    %rdi, %r10
    jl      .Lrowloop

.Lret:
    movq    0(%rsp), %rbx
    addq    $32, %rsp
    ret

    .section .rodata
    .align 32
.Lzero:
    .double 0.0
    .double 0.0
    .double 0.0
    .double 0.0
    .text
    .size spmv, .-spmv
