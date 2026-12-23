/*  G = (A*B)(C*D)   --  x86-64, System V, GNU as (AT&T syntax)
 *
 *  ni=rdi  nj=rsi  nk=rdx  nl=rcx  nm=r8  E=r9
 *  A=8(%rsp) B=16(%rsp) F=24(%rsp) C=32(%rsp) D=40(%rsp) G=48(%rsp)   on entry
 *
 *  After the six callee-saved pushes (48 bytes) the stack arguments are
 *  at  56(A) 64(B) 72(F) 80(C) 88(D) 96(G) (%rsp).
 *
 *  rdi, rsi, rdx, rcx, r8, r9 are never modified, so the three products read
 *  their dimensions directly out of them.
 *
 *  Common loop nest for  X = Y * Z  (X is p x q, Y is p x r, Z is r x q)
 *      r13 -> row i of X (stride 8*q)
 *      r14 -> row i of Y (stride 8*r)
 *      r12 -> base of Z
 *      r15 -> row k of Z (restarts at r12 for each i, stride 8*q per k)
 *      rbx = i, rbp = k, rax = j
 *      r10 = q & -4, r11 = q & -8
 */

        .text
        .globl  mm3
        .type   mm3, @function
        .p2align 4, 0x90
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        /* ================= E = A * B =================  E: ni x nj */
        movq    %r9, %r13               /* X = E                */
        movq    56(%rsp), %r14          /* Y = A                */
        movq    64(%rsp), %r12          /* Z = B                */
        movq    %rsi, %r10              /* q = nj               */
        movq    %r10, %r11
        andq    $-4, %r10
        andq    $-8, %r11
        xorl    %ebx, %ebx              /* i = 0                */
        .p2align 4, 0x90
.Lrow1:
        xorl    %ebp, %ebp              /* k = 0                */
        movq    %r12, %r15              /* Z row k=0            */
        /* --- zero row i of E --- */
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz1x:
        cmpq    %r10, %rax
        jae     .Lz1s
        vmovupd %ymm0, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz1x
.Lz1s:
        cmpq    %rsi, %rax
        jae     .Lk1
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz1s
        /* --- k loop --- */
.Lk1:
        vbroadcastsd (%r14,%rbp,8), %ymm0
        xorl    %eax, %eax
.Lw1:
        cmpq    %r11, %rax
        jae     .Lv1
        vmovupd (%r13,%rax,8), %ymm1
        vmovupd 32(%r13,%rax,8), %ymm3
        vmovupd (%r15,%rax,8), %ymm2
        vmovupd 32(%r15,%rax,8), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%r13,%rax,8)
        vmovupd %ymm3, 32(%r13,%rax,8)
        addq    $8, %rax
        jmp     .Lw1
.Lv1:
        cmpq    %r10, %rax
        jae     .Ls1
        vmovupd (%r13,%rax,8), %ymm1
        vmovupd (%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lv1
.Ls1:
        cmpq    %rsi, %rax
        jae     .Lke1
        vmovsd  (%r13,%rax,8), %xmm1
        vmovsd  (%r15,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        incq    %rax
        jmp     .Ls1
.Lke1:
        leaq    (%r15,%rsi,8), %r15     /* next row of Z        */
        incq    %rbp
        cmpq    %rdx, %rbp              /* k < nk               */
        jb      .Lk1
        /* next i */
        leaq    (%r13,%rsi,8), %r13     /* X row += 8*q         */
        leaq    (%r14,%rdx,8), %r14     /* Y row += 8*r         */
        incq    %rbx
        cmpq    %rdi, %rbx              /* i < ni               */
        jb      .Lrow1

        /* ================= F = C * D =================  F: nj x nl */
        movq    72(%rsp), %r13          /* X = F                */
        movq    80(%rsp), %r14          /* Y = C                */
        movq    88(%rsp), %r12          /* Z = D                */
        movq    %rcx, %r10              /* q = nl               */
        movq    %r10, %r11
        andq    $-4, %r10
        andq    $-8, %r11
        xorl    %ebx, %ebx              /* i = 0                */
        .p2align 4, 0x90
.Lrow2:
        xorl    %ebp, %ebp              /* k = 0                */
        movq    %r12, %r15              /* Z row k=0            */
        /* --- zero row i of F --- */
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz2x:
        cmpq    %r10, %rax
        jae     .Lz2s
        vmovupd %ymm0, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz2x
.Lz2s:
        cmpq    %rcx, %rax
        jae     .Lk2
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz2s
        /* --- k loop --- */
.Lk2:
        vbroadcastsd (%r14,%rbp,8), %ymm0
        xorl    %eax, %eax
.Lw2:
        cmpq    %r11, %rax
        jae     .Lv2
        vmovupd (%r13,%rax,8), %ymm1
        vmovupd 32(%r13,%rax,8), %ymm3
        vmovupd (%r15,%rax,8), %ymm2
        vmovupd 32(%r15,%rax,8), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%r13,%rax,8)
        vmovupd %ymm3, 32(%r13,%rax,8)
        addq    $8, %rax
        jmp     .Lw2
.Lv2:
        cmpq    %r10, %rax
        jae     .Ls2
        vmovupd (%r13,%rax,8), %ymm1
        vmovupd (%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lv2
.Ls2:
        cmpq    %rcx, %rax
        jae     .Lke2
        vmovsd  (%r13,%rax,8), %xmm1
        vmovsd  (%r15,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        incq    %rax
        jmp     .Ls2
.Lke2:
        leaq    (%r15,%rcx,8), %r15     /* next row of Z        */
        incq    %rbp
        cmpq    %r8, %rbp               /* k < nm               */
        jb      .Lk2
        /* next i */
        leaq    (%r13,%rcx,8), %r13     /* X row += 8*q         */
        leaq    (%r14,%r8,8), %r14      /* Y row += 8*r         */
        incq    %rbx
        cmpq    %rsi, %rbx              /* i < nj               */
        jb      .Lrow2

        /* ================= G = E * F =================  G: ni x nl */
        movq    96(%rsp), %r13          /* X = G                */
        movq    %r9, %r14               /* Y = E                */
        movq    72(%rsp), %r12          /* Z = F                */
        movq    %rcx, %r10              /* q = nl               */
        movq    %r10, %r11
        andq    $-4, %r10
        andq    $-8, %r11
        xorl    %ebx, %ebx              /* i = 0                */
        .p2align 4, 0x90
.Lrow3:
        xorl    %ebp, %ebp              /* k = 0                */
        movq    %r12, %r15              /* Z row k=0            */
        /* --- zero row i of G --- */
        vpxor   %ymm0, %ymm0, %ymm0
        xorl    %eax, %eax
.Lz3x:
        cmpq    %r10, %rax
        jae     .Lz3s
        vmovupd %ymm0, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz3x
.Lz3s:
        cmpq    %rcx, %rax
        jae     .Lk3
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz3s
        /* --- k loop --- */
.Lk3:
        vbroadcastsd (%r14,%rbp,8), %ymm0
        xorl    %eax, %eax
.Lw3:
        cmpq    %r11, %rax
        jae     .Lv3
        vmovupd (%r13,%rax,8), %ymm1
        vmovupd 32(%r13,%rax,8), %ymm3
        vmovupd (%r15,%rax,8), %ymm2
        vmovupd 32(%r15,%rax,8), %ymm4
        vmulpd  %ymm0, %ymm2, %ymm2
        vmulpd  %ymm0, %ymm4, %ymm4
        vaddpd  %ymm1, %ymm2, %ymm1
        vaddpd  %ymm3, %ymm4, %ymm3
        vmovupd %ymm1, (%r13,%rax,8)
        vmovupd %ymm3, 32(%r13,%rax,8)
        addq    $8, %rax
        jmp     .Lw3
.Lv3:
        cmpq    %r10, %rax
        jae     .Ls3
        vmovupd (%r13,%rax,8), %ymm1
        vmovupd (%r15,%rax,8), %ymm2
        vmulpd  %ymm0, %ymm2, %ymm2
        vaddpd  %ymm1, %ymm2, %ymm1
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lv3
.Ls3:
        cmpq    %rcx, %rax
        jae     .Lke3
        vmovsd  (%r13,%rax,8), %xmm1
        vmovsd  (%r15,%rax,8), %xmm2
        vmulsd  %xmm0, %xmm2, %xmm2
        vaddsd  %xmm1, %xmm2, %xmm1
        vmovsd  %xmm1, (%r13,%rax,8)
        incq    %rax
        jmp     .Ls3
.Lke3:
        leaq    (%r15,%rcx,8), %r15     /* next row of Z        */
        incq    %rbp
        cmpq    %rsi, %rbp              /* k < nj               */
        jb      .Lk3
        /* next i */
        leaq    (%r13,%rcx,8), %r13     /* X row += 8*q         */
        leaq    (%r14,%rsi,8), %r14     /* Y row += 8*r         */
        incq    %rbx
        cmpq    %rdi, %rbx              /* i < ni               */
        jb      .Lrow3

        vzeroupper
        popq    %r15
        popq    %r14
        popq    %r13
        popq    %r12
        popq    %rbp
        popq    %rbx
        ret
        .size   mm3, .-mm3

        .section .note.GNU-stack,"",@progbits
