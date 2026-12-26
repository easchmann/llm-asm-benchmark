        .section .rodata
        .align 32
.Lthird:
        .double 0.3333333333333333333

        .text
        .globl jacobi1d
        .type jacobi1d, @function
jacobi1d:
        # rdi = tsteps, rsi = n, rdx = A, rcx = B
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r15      # r15 = tsteps counter
        mov     %rsi, %r14      # r14 = n
        mov     %rdx, %r12      # r12 = A
        mov     %rcx, %r13      # r13 = B

        cmp     $3, %r14
        jl      .Ldone

        vbroadcastsd .Lthird(%rip), %ymm0   # ymm0 = {1/3,1/3,1/3,1/3}; xmm0 usable for scalar too

        mov     %r14, %rax
        sub     $2, %rax        # rax = last valid interior index (n-2)

.Louter:
        test    %r15, %r15
        jle     .Ldone

        # ---------- phase 1: B[i] = (A[i-1]+A[i]+A[i+1]) / 3,  i = 1..n-2 ----------
        mov     $1, %rbx        # rbx = i

.Lv1:
        mov     %rbx, %rcx
        add     $3, %rcx
        cmp     %rax, %rcx
        jg      .Ls1
        lea     -8(%r12,%rbx,8), %rdx     # &A[i-1]
        vmovupd (%rdx), %ymm1             # A[i-1 .. i+2]
        vmovupd 8(%rdx), %ymm2            # A[i   .. i+3]
        vmovupd 16(%rdx), %ymm3           # A[i+1 .. i+4]
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        lea     (%r13,%rbx,8), %rdx       # &B[i]
        vmovupd %ymm1, (%rdx)
        add     $4, %rbx
        jmp     .Lv1

.Ls1:
        cmp     %rax, %rbx
        jg      .Lphase2
.Lscal1:
        vmovsd  -8(%r12,%rbx,8), %xmm1
        vaddsd  (%r12,%rbx,8), %xmm1, %xmm1
        vaddsd  8(%r12,%rbx,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r13,%rbx,8)
        inc     %rbx
        cmp     %rax, %rbx
        jle     .Lscal1

.Lphase2:
        # ---------- phase 2: A[i] = (B[i-1]+B[i]+B[i+1]) / 3,  i = 1..n-2 ----------
        mov     $1, %rbx

.Lv2:
        mov     %rbx, %rcx
        add     $3, %rcx
        cmp     %rax, %rcx
        jg      .Ls2
        lea     -8(%r13,%rbx,8), %rdx     # &B[i-1]
        vmovupd (%rdx), %ymm1
        vmovupd 8(%rdx), %ymm2
        vmovupd 16(%rdx), %ymm3
        vaddpd  %ymm2, %ymm1, %ymm1
        vaddpd  %ymm3, %ymm1, %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        lea     (%r12,%rbx,8), %rdx       # &A[i]
        vmovupd %ymm1, (%rdx)
        add     $4, %rbx
        jmp     .Lv2

.Ls2:
        cmp     %rax, %rbx
        jg      .Lendphase
.Lscal2:
        vmovsd  -8(%r13,%rbx,8), %xmm1
        vaddsd  (%r13,%rbx,8), %xmm1, %xmm1
        vaddsd  8(%r13,%rbx,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%r12,%rbx,8)
        inc     %rbx
        cmp     %rax, %rbx
        jle     .Lscal2

.Lendphase:
        dec     %r15
        jmp     .Louter

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        ret
        .size jacobi1d, .-jacobi1d
