# =============================================================================
# void mm3(long ni, long nj, long nk, long nl, long nm,
#          double *E, const double *A, const double *B,
#          double *F, const double *C, const double *D,
#          double *G)
#
# Computes G = (A * B) * (C * D), using E and F as scratch for the
# intermediate products E = A*B and F = C*D.  All matrices are row-major.
#
# Parameter registers (kept for the whole function):
#   %rdi = ni   %rsi = nj   %rdx = nk   %rcx = nl   %r8 = nm   %r9 = E
# On entry the stack holds: A@8(%rsp)  B@16  F@24  C@32  D@40  G@48
# After the six pushes below:      A@56(%rsp)  B@64  F@72  C@80  D@88  G@96
#
# Per product X = Y*Z the registers are:
#   %rbx  row index i          %rbp  inner index k
#   %r13  row pointer of X     %r14  row pointer of Y
#   %r12  base pointer of Z    %r15  current row pointer of Z
#   %rax  column index j       %r10  q & -4 (vector part length)
#   %r11  inner dimension r
# =============================================================================

        .text
        .globl  mm3
        .type   mm3, @function
mm3:
        pushq   %rbx
        pushq   %rbp
        pushq   %r12
        pushq   %r13
        pushq   %r14
        pushq   %r15

        # ---- product 1:  E = A * B   (ni x nk)*(nk x nj) = ni x nj ----
        movq    %rdx, %r11              # r11 = nk
        movq    %r9, %r13               # r13 = E
        movq    56(%rsp), %r14          # r14 = A
        movq    64(%rsp), %r12          # r12 = B
        movq    %rsi, %r10
        andq    $-4, %r10               # r10 = nj & -4
        xorl    %ebx, %ebx              # i = 0

.Lrow1:
        cmpq    %rdi, %rbx
        jge     .Lrow1done

        # zero row i of E
        xorq    %rax, %rax
        vxorpd  %ymm1, %ymm1, %ymm1
.Lz1v:
        cmpq    %r10, %rax
        jae     .Lz1s
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz1v
.Lz1s:
        cmpq    %rsi, %rax
        jge     .Lz1e
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz1s
.Lz1e:

        xorl    %ebp, %ebp              # k = 0
        movq    %r12, %r15              # r15 = row k of B
.Lk1:
        cmpq    %r11, %rbp
        jge     .Lk1done
        vbroadcastsd (%r14,%rbp,8), %ymm0

        xorq    %rax, %rax              # j = 0
.Lv1:
        cmpq    %r10, %rax
        jae     .Ls1
        vmovupd (%r15,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r13,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lv1
.Ls1:
        cmpq    %rsi, %rax
        jge     .Lk1next
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .Ls1
.Lk1next:
        incq    %rbp
        leaq    (%r15,%rsi,8), %r15     # next row of B
        jmp     .Lk1
.Lk1done:
        incq    %rbx
        leaq    (%r13,%rsi,8), %r13     # next row of E
        leaq    (%r14,%rdx,8), %r14     # next row of A
        jmp     .Lrow1
.Lrow1done:

        # ---- product 2:  F = C * D   (nj x nm)*(nm x nl) = nj x nl ----
        movq    72(%rsp), %r13          # r13 = F
        movq    80(%rsp), %r14          # r14 = C
        movq    88(%rsp), %r12          # r12 = D
        movq    %r8, %r11               # r11 = nm
        movq    %rcx, %r10
        andq    $-4, %r10               # r10 = nl & -4
        xorl    %ebx, %ebx              # i = 0

.Lrow2:
        cmpq    %rsi, %rbx
        jge     .Lrow2done

        xorq    %rax, %rax
        vxorpd  %ymm1, %ymm1, %ymm1
.Lz2v:
        cmpq    %r10, %rax
        jae     .Lz2s
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz2v
.Lz2s:
        cmpq    %rcx, %rax
        jge     .Lz2e
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz2s
.Lz2e:

        xorl    %ebp, %ebp              # k = 0
        movq    %r12, %r15              # r15 = row k of D
.Lk2:
        cmpq    %r11, %rbp
        jge     .Lk2done
        vbroadcastsd (%r14,%rbp,8), %ymm0

        xorq    %rax, %rax
.Lv2:
        cmpq    %r10, %rax
        jae     .Ls2
        vmovupd (%r15,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r13,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lv2
.Ls2:
        cmpq    %rcx, %rax
        jge     .Lk2next
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .Ls2
.Lk2next:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15     # next row of D
        jmp     .Lk2
.Lk2done:
        incq    %rbx
        leaq    (%r13,%rcx,8), %r13     # next row of F
        leaq    (%r14,%r8,8), %r14      # next row of C
        jmp     .Lrow2
.Lrow2done:

        # ---- product 3:  G = E * F   (ni x nj)*(nj x nl) = ni x nl ----
        movq    96(%rsp), %r13          # r13 = G
        movq    %r9, %r14               # r14 = E
        movq    72(%rsp), %r12          # r12 = F
        movq    %rsi, %r11              # r11 = nj
        movq    %rcx, %r10
        andq    $-4, %r10               # r10 = nl & -4
        xorl    %ebx, %ebx              # i = 0

.Lrow3:
        cmpq    %rdi, %rbx
        jge     .Lrow3done

        xorq    %rax, %rax
        vxorpd  %ymm1, %ymm1, %ymm1
.Lz3v:
        cmpq    %r10, %rax
        jae     .Lz3s
        vmovupd %ymm1, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lz3v
.Lz3s:
        cmpq    %rcx, %rax
        jge     .Lz3e
        movq    $0, (%r13,%rax,8)
        incq    %rax
        jmp     .Lz3s
.Lz3e:

        xorl    %ebp, %ebp              # k = 0
        movq    %r12, %r15              # r15 = row k of F
.Lk3:
        cmpq    %r11, %rbp
        jge     .Lk3done
        vbroadcastsd (%r14,%rbp,8), %ymm0

        xorq    %rax, %rax
.Lv3:
        cmpq    %r10, %rax
        jae     .Ls3
        vmovupd (%r15,%rax,8), %ymm1
        vmulpd  %ymm0, %ymm1, %ymm1
        vmovupd (%r13,%rax,8), %ymm2
        vaddpd  %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%r13,%rax,8)
        addq    $4, %rax
        jmp     .Lv3
.Ls3:
        cmpq    %rcx, %rax
        jge     .Lk3next
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  (%r13,%rax,8), %xmm2
        vaddsd  %xmm1, %xmm2, %xmm2
        vmovsd  %xmm2, (%r13,%rax,8)
        incq    %rax
        jmp     .Ls3
.Lk3next:
        incq    %rbp
        leaq    (%r15,%rcx,8), %r15     # next row of F
        jmp     .Lk3
.Lk3done:
        incq    %rbx
        leaq    (%r13,%rcx,8), %r13     # next row of G
        leaq    (%r14,%rsi,8), %r14     # next row of E
        jmp     .Lrow3
.Lrow3done:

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
