# mm2 - GNU as, AT&T syntax, x86-64 System V
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# System V classification (args processed in order, each takes the next
# register of its class):
#   ni -> %rdi, nj -> %rsi, nk -> %rdx, nl -> %rcx
#   alpha -> %xmm0, beta -> %xmm1
#   tmp (5th INTEGER arg) -> %r8,  A (6th INTEGER arg) -> %r9
#   B, C, D on the stack:
#     stack arg k (0-based, after return address) lives at 8 + 8k
#     before the prologue.  After 6 pushes (48 bytes) + subq $32:
#       B at 88(%rsp), C at 96(%rsp), D at 104(%rsp)
#
# Phase 1: tmp = alpha * (A * B)      (A: ni x nk, B: nk x nj)
# Phase 2: D    = beta * D + tmp * C  (C: nj x nl, D: ni x nl)
#
# Row-major layout.

    .text
    .p2align 4
    .globl mm2
    .type mm2, @function
mm2:
    pushq   %rbp
    pushq   %rbx
    pushq   %r12
    pushq   %r13
    pushq   %r14
    pushq   %r15
    subq    $32, %rsp

    # Register map:
    #   r12 = ni, r13 = nj*8, r14 = nk*8, r15 = nl*8
    #   r8 = tmp, r9 = A, r10 = B, r11 = C, rbx = D
    #   ymm14 = alpha broadcast, ymm15 = beta broadcast
    # Local stack area (32 bytes):
    #   0(%rsp)  = nj*8 rounded down to multiple of 32 (vector loop limit)
    #   8(%rsp)  = nl*8 rounded down to multiple of 32
    #   16(%rsp) = phase-1 row counter
    #   24(%rsp) = phase-2 row counter

    movq    %rdi, %r12              # ni
    movq    %rsi, %r13
    shlq    $3, %r13                # nj*8
    movq    %rdx, %r14
    shlq    $3, %r14                # nk*8
    movq    %rcx, %r15
    shlq    $3, %r15                # nl*8
    # %r8 already holds tmp, %r9 already holds A
    movq    88(%rsp), %r10          # B
    movq    96(%rsp), %r11          # C
    movq    104(%rsp), %rbx         # D

    movq    %r13, %rax
    andq    $-32, %rax
    movq    %rax, (%rsp)            # nj*8 & ~31
    movq    %r15, %rax
    andq    $-32, %rax
    movq    %rax, 8(%rsp)           # nl*8 & ~31

    vbroadcastsd %xmm0, %ymm14      # alpha in all lanes
    vbroadcastsd %xmm1, %ymm15      # beta in all lanes

    # ------------------------------------------------------------------
    # Phase 1: tmp = alpha * (A * B)
    # ------------------------------------------------------------------
    movq    %r9, %rsi               # rsi = current A row
    movq    %r8, %rdx               # rdx = current tmp row
    movq    %r12, 16(%rsp)          # i counter
.Li1:
    # ---- zero tmp row: nj doubles at [rdx] ----
    xorl    %ecx, %ecx              # byte offset
    movq    (%rsp), %rax            # vector limit
    vxorpd  %xmm0, %xmm0, %xmm0
.Lzv:
    cmpq    %rax, %rcx
    jae     .Lzt
    vmovupd %ymm0, (%rdx,%rcx)
    addq    $32, %rcx
    jmp     .Lzv
.Lzt:
    cmpq    %r13, %rcx
    jae     .Lzt_done
    movq    $0, (%rdx,%rcx)
    addq    $8, %rcx
    jmp     .Lzt
.Lzt_done:

    # ---- k loop: A[i,k] broadcast, saxpy over tmp row with B row k ----
    xorl    %ecx, %ecx              # byte offset of A element (k*8)
.Lk:
    cmpq    %r14, %rcx
    jae     .Lk_end
    vbroadcastsd (%rsi,%rcx), %ymm0
    movq    %r10, %rbp              # rbp = current B row
    movq    (%rsp), %rdi            # vector limit (nj*8 & ~31)
    xorl    %eax, %eax
.Ljv:
    cmpq    %rdi, %rax
    jae     .Ljt
    vmulpd  (%rbp,%rax), %ymm0, %ymm2
    vaddpd  (%rdx,%rax), %ymm2, %ymm1
    vmovupd %ymm1, (%rdx,%rax)
    addq    $32, %rax
    jmp     .Ljv
.Ljt:
    cmpq    %r13, %rax
    jae     .Ljt_end
    vmulsd  (%rbp,%rax), %xmm0, %xmm2
    vaddsd  (%rdx,%rax), %xmm2, %xmm1
    vmovsd  %xmm1, (%rdx,%rax)
    addq    $8, %rax
    jmp     .Ljt
.Ljt_end:
    addq    $8, %rcx                # next A element
    addq    %r13, %r10              # next B row
    jmp     .Lk
.Lk_end:

    # ---- scale tmp row by alpha ----
    movq    (%rsp), %rbp            # vector limit
    xorl    %eax, %eax
.Lsv:
    cmpq    %rbp, %rax
    jae     .Lst
    vmulpd  (%rdx,%rax), %ymm14, %ymm1
    vmovupd %ymm1, (%rdx,%rax)
    addq    $32, %rax
    jmp     .Lsv
.Lst:
    cmpq    %r13, %rax
    jae     .Lst_end
    vmulsd  (%rdx,%rax), %xmm14, %xmm1
    vmovsd  %xmm1, (%rdx,%rax)
    addq    $8, %rax
    jmp     .Lst
.Lst_end:

    addq    %r14, %rsi              # advance to next A row
    addq    %r13, %rdx              # advance to next tmp row
    decq    16(%rsp)
    jnz     .Li1

    # ------------------------------------------------------------------
    # Phase 2: D = beta*D + tmp * C
    # For each row i: scale D row by beta, then saxpy over j with
    # tmp[i,j] and row j of C.
    # ------------------------------------------------------------------
    movq    %rbx, %rsi              # rsi = current D row
    movq    %r8, %rdx               # rdx = current tmp row
    movq    %r12, 24(%rsp)          # i counter
.Li2:
    # ---- scale D row by beta ----
    movq    8(%rsp), %rbp           # vector limit (nl*8 & ~31)
    xorl    %eax, %eax
.Ldv:
    cmpq    %rbp, %rax
    jae     .Ldt
    vmulpd  (%rsi,%rax), %ymm15, %ymm1
    vmovupd %ymm1, (%rsi,%rax)
    addq    $32, %rax
    jmp     .Ldv
.Ldt:
    cmpq    %r15, %rax
    jae     .Ldt_end
    vmulsd  (%rsi,%rax), %xmm15, %xmm1
    vmovsd  %xmm1, (%rsi,%rax)
    addq    $8, %rax
    jmp     .Ldt
.Ldt_end:

    # ---- accumulate tmp row times C ----
    movq    %r11, %rcx              # rcx = row 0 of C
    xorl    %eax, %eax              # j byte offset
.Lj2:
    cmpq    %r13, %rax
    jae     .Lj2_end
    vbroadcastsd (%rdx,%rax), %ymm0    # t = tmp[i,j]
    movq    8(%rsp), %rbx           # vector limit (nl*8 & ~31)
    xorl    %ebp, %ebp              # l byte offset
.Llv:
    cmpq    %rbx, %rbp
    jae     .Llt
    vmulpd  (%rcx,%rbp), %ymm0, %ymm2
    vaddpd  (%rsi,%rbp), %ymm2, %ymm3
    vmovupd %ymm3, (%rsi,%rbp)
    addq    $32, %rbp
    jmp     .Llv
.Llt:
    cmpq    %r15, %rbp
    jae     .Llt_end
    vmulsd  (%rcx,%rbp), %xmm0, %xmm2
    vaddsd  (%rsi,%rbp), %xmm2, %xmm3
    vmovsd  %xmm3, (%rsi,%rbp)
    addq    $8, %rbp
    jmp     .Llt
.Llt_end:
    addq    $8, %rax                # next j
    addq    %r15, %rcx              # next C row
    jmp     .Lj2
.Lj2_end:

    addq    %r15, %rsi              # next D row
    addq    %r13, %rdx              # next tmp row
    decq    24(%rsp)
    jnz     .Li2

    vzeroupper
    addq    $32, %rsp
    popq    %r15
    popq    %r14
    popq    %r13
    popq    %r12
    popq    %rbx
    popq    %rbp
    ret

    .size mm2, .-mm2
