    .text
    .globl mm2
    .type mm2, @function

# void mm2(long ni, long nj, long nk, long nl,
#          double alpha, double beta,
#          double *tmp, const double *A, const double *B,
#          const double *C, double *D)

# SysV AMD64 args:
#   %rdi=ni  %rsi=nj  %rdx=nk  %rcx=nl
#   %xmm0=alpha  %xmm1=beta
#   %r8=tmp  %r9=A
#   16(%rbp)=B  24(%rbp)=C  32(%rbp)=D

mm2:
    pushq   %rbp
    movq    %rsp, %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $24, %rsp           # 40+24 = 64 -> 16-byte aligned

    movq    %rdi, %r10          # ni
    movq    %rsi, %r11          # nj
    movq    %rdx, %rbx          # nk
    movq    %rcx, %r15          # nl
    movq    %r8,  %r12          # tmp
    movq    %r9,  %r13          # A
    movq    16(%rbp), %r14      # B
    movq    24(%rbp), %rax
    movq    %rax, (%rsp)        # C
    movq    32(%rbp), %rax
    movq    %rax, 8(%rsp)       # D

    vbroadcastsd %xmm0, %ymm8   # alpha
    vbroadcastsd %xmm1, %ymm9   # beta

    movq    %r11, %rsi
    andq    $-4, %rsi           # nj4 = nj & ~3 (vector width in j)

    xorq    %r8, %r8            # i = 0

# -------------------------------
# Part 1: tmp = alpha * (A * B)
# -------------------------------
.L1i:
    cmpq    %r10, %r8
    jge     .L1i_end

    movq    %r8, %rcx
    imulq   %r11, %rcx
    leaq    (%r12,%rcx,8), %rdi       # tmprow
    movq    %r8, %rcx
    imulq   %rbx, %rcx
    leaq    (%r13,%rcx,8), %rdx       # Arow

    # zero tmprow
    movq    %rdi, %rcx
    movq    %r11, %r9
.L1clr:
    cmpq    $4, %r9
    jl      .L1clr_t
    vxorpd  %ymm0, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r9
    jmp     .L1clr
.L1clr_t:
    testq   %r9, %r9
    jz      .L1clr_d
.L1clr_s:
    movq    $0, (%rcx)
    addq    $8, %rcx
    decq    %r9
    jnz     .L1clr_s
.L1clr_d:

    # k loop
    xorq    %r9, %r9                  # k = 0
.L1k:
    cmpq    %rbx, %r9
    jge     .L1k_end

    vbroadcastsd (%rdx,%r9,8), %ymm0  # ymm0 = A(i,k)

    movq    %r9, %rcx
    imulq   %r11, %rcx
    leaq    (%r14,%rcx,8), %rcx       # Brow = B + k*nj

    xorq    %rax, %rax                # j = 0
.L1jv:
    cmpq    %rsi, %rax
    jge     .L1jv_end
    vmovupd (%rcx,%rax,8), %ymm1
    vmovupd (%rdi,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdi,%rax,8)
    addq    $4, %rax
    jmp     .L1jv
.L1jv_end:
.L1js:
    cmpq    %r11, %rax
    jge     .L1js_end
    vmovsd  (%rcx,%rax,8), %xmm1
    vmovsd  (%rdi,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdi,%rax,8)
    incq    %rax
    jmp     .L1js
.L1js_end:

    incq    %r9
    jmp     .L1k
.L1k_end:

    # tmprow *= alpha
    movq    %rdi, %rcx
    movq    %r11, %r9
.L1al:
    cmpq    $4, %r9
    jl      .L1al_t
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm8, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r9
    jmp     .L1al
.L1al_t:
    testq   %r9, %r9
    jz      .L1al_d
.L1al_s:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm8, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %r9
    jnz     .L1al_s
.L1al_d:

    incq    %r8
    jmp     .L1i
.L1i_end:

# -------------------------------
# Part 2: D = tmp*C + beta*D
# -------------------------------
    movq    (%rsp), %r13              # C
    movq    8(%rsp), %r14             # D

    movq    %r15, %rsi
    andq    $-4, %rsi                 # nl4 = nl & ~3

    xorq    %r8, %r8                  # i = 0
.L2i:
    cmpq    %r10, %r8
    jge     .L2i_end

    movq    %r8, %rcx
    imulq   %r11, %rcx
    leaq    (%r12,%rcx,8), %rdi       # tmprow
    movq    %r8, %rcx
    imulq   %r15, %rcx
    leaq    (%r14,%rcx,8), %rdx       # Drow

    # Drow *= beta
    movq    %rdx, %rcx
    movq    %r15, %r9
.L2be:
    cmpq    $4, %r9
    jl      .L2be_t
    vmovupd (%rcx), %ymm0
    vmulpd  %ymm9, %ymm0, %ymm0
    vmovupd %ymm0, (%rcx)
    addq    $32, %rcx
    subq    $4, %r9
    jmp     .L2be
.L2be_t:
    testq   %r9, %r9
    jz      .L2be_d
.L2be_s:
    vmovsd  (%rcx), %xmm0
    vmulsd  %xmm9, %xmm0, %xmm0
    vmovsd  %xmm0, (%rcx)
    addq    $8, %rcx
    decq    %r9
    jnz     .L2be_s
.L2be_d:

    # j loop: D row += tmp(i,j) * C row j
    xorq    %r9, %r9                  # j = 0
.L2j:
    cmpq    %r11, %r9
    jge     .L2j_end

    vbroadcastsd (%rdi,%r9,8), %ymm0   # ymm0 = tmp(i,j)

    movq    %r9, %rcx
    imulq   %r15, %rcx
    leaq    (%r13,%rcx,8), %rcx       # Crow = C + j*nl

    xorq    %rax, %rax                # l = 0
.L2lv:
    cmpq    %rsi, %rax
    jge     .L2lv_end
    vmovupd (%rcx,%rax,8), %ymm1
    vmovupd (%rdx,%rax,8), %ymm2
    vmulpd  %ymm0, %ymm1, %ymm1
    vaddpd  %ymm2, %ymm1, %ymm2
    vmovupd %ymm2, (%rdx,%rax,8)
    addq    $4, %rax
    jmp     .L2lv
.L2lv_end:
.L2ls:
    cmpq    %r15, %rax
    jge     .L2ls_end
    vmovsd  (%rcx,%rax,8), %xmm1
    vmovsd  (%rdx,%rax,8), %xmm2
    vmulsd  %xmm0, %xmm1, %xmm1
    vaddsd  %xmm2, %xmm1, %xmm2
    vmovsd  %xmm2, (%rdx,%rax,8)
    incq    %rax
    jmp     .L2ls
.L2ls_end:

    incq    %r9
    jmp     .L2j
.L2j_end:

    incq    %r8
    jmp     .L2i
.L2i_end:

    addq    $24, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
