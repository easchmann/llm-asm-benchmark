# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
# rdi=ni rsi=nj rdx=nk rcx=nl xmm0=alpha xmm1=beta r8=tmp r9=A
# stack: B, C, D

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        movq    56(%rsp), %r10          # B
        movq    64(%rsp), %r11          # C
        movq    72(%rsp), %rbx          # D

        vbroadcastsd %xmm0, %ymm2       # alpha
        vbroadcastsd %xmm1, %ymm3       # beta

        # ---------------- Phase 1: tmp = alpha * A * B ----------------
        movq    %r8, %r12               # tmp row ptr
        movq    %r9, %r13               # A row ptr
        leaq    -3(%rsi), %r9           # vector limit for nj
        xorq    %r15, %r15              # i
.Li1:
        cmpq    %rdi, %r15
        jge     .Lphase2

        # zero tmp row
        vxorpd  %ymm4, %ymm4, %ymm4
        xorl    %eax, %eax
.Lz:
        cmpq    %r9, %rax
        jge     .Lzt
        vmovupd %ymm4, (%r12,%rax,8)
        addq    $4, %rax
        jmp     .Lz
.Lzt:
        cmpq    %rsi, %rax
        jge     .Lzd
        movq    $0, (%r12,%rax,8)
        incq    %rax
        jmp     .Lzt
.Lzd:
        xorl    %ebp, %ebp              # k
        movq    %r10, %r14              # B row ptr
.Lk:
        cmpq    %rdx, %rbp
        jge     .Lkd
        vbroadcastsd (%r13,%rbp,8), %ymm5
        xorl    %eax, %eax
.Lv:
        cmpq    %r9, %rax
        jge     .Lvt
        vmulpd  (%r14,%rax,8), %ymm5, %ymm6
        vaddpd  (%r12,%rax,8), %ymm6, %ymm6
        vmovupd %ymm6, (%r12,%rax,8)
        addq    $4, %rax
        jmp     .Lv
.Lvt:
        cmpq    %rsi, %rax
        jge     .Lvd
        vmulsd  (%r14,%rax,8), %xmm5, %xmm6
        vaddsd  (%r12,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r12,%rax,8)
        incq    %rax
        jmp     .Lvt
.Lvd:
        leaq    (%r14,%rsi,8), %r14
        incq    %rbp
        jmp     .Lk
.Lkd:
        # scale tmp row by alpha
        xorl    %eax, %eax
.Ls:
        cmpq    %r9, %rax
        jge     .Lst
        vmulpd  (%r12,%rax,8), %ymm2, %ymm6
        vmovupd %ymm6, (%r12,%rax,8)
        addq    $4, %rax
        jmp     .Ls
.Lst:
        cmpq    %rsi, %rax
        jge     .Lsd
        vmulsd  (%r12,%rax,8), %xmm0, %xmm6
        vmovsd  %xmm6, (%r12,%rax,8)
        incq    %rax
        jmp     .Lst
.Lsd:
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r13,%rdx,8), %r13
        incq    %r15
        jmp     .Li1

        # ---------------- Phase 2: D = beta*D + tmp * C ----------------
.Lphase2:
        movq    %r8, %r12               # tmp row ptr
        movq    %rbx, %r13              # D row ptr
        leaq    -3(%rcx), %r9           # vector limit for nl
        xorq    %r15, %r15              # i
.Li2:
        cmpq    %rdi, %r15
        jge     .Ldone

        # scale D row by beta
        xorl    %eax, %eax
.Lb:
        cmpq    %r9, %rax
        jge     .Lbt
        vmulpd  (%r13,%rax,8), %ymm3, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lb
.Lbt:
        cmpq    %rcx, %rax
        jge     .Lbd
        vmulsd  (%r13,%rax,8), %xmm1, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        incq    %rax
        jmp     .Lbt
.Lbd:
        xorl    %ebp, %ebp              # j
        movq    %r11, %r14              # C row ptr
.Lj:
        cmpq    %rsi, %rbp
        jge     .Ljd
        vbroadcastsd (%r12,%rbp,8), %ymm5
        xorl    %eax, %eax
.Lw:
        cmpq    %r9, %rax
        jge     .Lwt
        vmulpd  (%r14,%rax,8), %ymm5, %ymm6
        vaddpd  (%r13,%rax,8), %ymm6, %ymm6
        vmovupd %ymm6, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lw
.Lwt:
        cmpq    %rcx, %rax
        jge     .Lwd
        vmulsd  (%r14,%rax,8), %xmm5, %xmm6
        vaddsd  (%r13,%rax,8), %xmm6, %xmm6
        vmovsd  %xmm6, (%r13,%rax,8)
        incq    %rax
        jmp     .Lwt
.Lwd:
        leaq    (%r14,%rcx,8), %r14
        incq    %rbp
        jmp     .Lj
.Ljd:
        leaq    (%r12,%rsi,8), %r12
        leaq    (%r13,%rcx,8), %r13
        incq    %r15
        jmp     .Li2

.Ldone:
        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm2, .-mm2
        .section .note.GNU-stack,"",@progbits
