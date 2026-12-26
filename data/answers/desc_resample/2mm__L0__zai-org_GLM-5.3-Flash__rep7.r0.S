# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C, double *D)
#
# tmp = alpha * A(ni x nk) * B(nk x nj)
# D   = beta * D(ni x nl) + tmp(ni x nj) * C(nj x nl)
#
# Gaussian, AT&T syntax.

        .text
        .p2align 4
        .globl mm2
        .type mm2, @function
mm2:
        push %rbp
        mov %rsp, %rbp
        push %rbx
        push %r12
        push %r13
        push %r14
        sub $32, %rsp

        # Save arguments
        mov %rcx, (%rsp)        # nl
        mov 24(%rbp), %rax      # C
        mov %rax, 8(%rsp)
        mov 32(%rbp), %rax      # D
        mov %rax, 16(%rsp)
        mov %rsi, %r12          # nj
        mov %rdx, %r13          # nk
        mov %rdi, %r14          # ni
        movsd %xmm1, %xmm7      # beta

        # Phase 1 registers:
        #   rdi = i, r14 = ni, r12 = nj, r13 = nk
        #   rbx = tmp row, rsi = A row, rdx = B row, r11 = A row end
        #   r8 = tmp base, r9 = floor(nj/4)*4, rcx = tail index, rax = scratch
        #   xmm0 = alpha, xmm1 = alpha*A[i][k], xm7 untouched
        mov %r9, %rsi           # A row pointer
        mov 16(%rbp), %rdx      # B row pointer
        mov %r8, %rbx           # tmp row pointer
        xor %edi, %edi          # i = 0
        mov %r12, %r9
        and $-4, %r9            # vector part of nj

.Lrow:
        # tmp[i*ncol + j] = 0 for j < nj, vectorized over j
        vpxor %xmm4, %xmm4, %xmm4
        xor %eax, %eax
.Lzvec:
        cmp %r9, %rax
        jae .Lztail
        vmovupd %ymm4, (%rbx,%rax,8)
        add $4, %rax
        jmp .Lzvec
.Lztail:
        mov %r9, %rcx
.Lzt:
        cmp %r12, %rcx
        jae .Lzdone
        vmovsd %xmm4, (%rbx,%rcx,8)
        inc %rcx
        jmp .Lzt
.Lzdone:
        lea (%rsi,%r13,8), %r11 # end of A row
.Lk:
        # a = alpha * A[i][k], broadcast to vector lanes
        vmovsd (%rsi), %xmm1
        add $8, %rsi
        mulsd %xmm0, %xmm1
        vbroadcastsd %xmm1, %ymm1
        # tmp row[j] += a * B[k][j] for j in [0, floor(nj/4)*4)
        xor %eax, %eax
.Ljvec:
        cmp %r9, %rax
        jae .Ljtail
        vmovupd (%rbx,%rax,8), %ymm2
        vmovupd (%rdx,%rax,8), %ymm3
        vmulpd %ymm1, %ymm3, %ymm3
        vaddpd %ymm3, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rax,8)
        add $4, %rax
        jmp .Ljvec
.Ljtail:                        # scalar remainder
        mov %r9, %rcx
.Ljt:
        cmp %r12, %rcx
        jae .Ljdone
        vmovsd (%rbx,%rcx,8), %xmm2
        vmovsd (%rdx,%rcx,8), %xmm3
        mulsd %xmm1, %xmm3
        addsd %xmm3, %xmm2
        vmovsd %xmm2, (%rbx,%rcx,8)
        inc %rcx
        jmp .Ljt
.Ljdone:
        lea (%rdx,%r12,8), %rdx # next B row
        cmp %r11, %rsi
        jb .Lk
.Lkend:
        lea (%rbx,%r12,8), %rbx # next tmp row
        inc %rdi
        cmp %r14, %rdi
        jb .Lrow

        # Phase 2 registers:
        #   rdi = i, r14 = ni, r12 = nj, r13 = nl
        #   rbx = D row, rdx = tmp row, rsi = C row, r11 = tmp row end
        #   r8 = tmp base, r9 = floor(nl/4)*4, rcx = tail index, rax = scratch
        #   xmm7 = beta, ymm1 = beta broadcast, xmm3 = tmp[i][k]
        mov %r8, %rdx           # tmp row pointer
        mov (%rsp), %r13        # nl
        mov 16(%rsp), %rbx      # D row pointer
        mov 8(%rsp), %rsi       # C row pointer
        xor %edi, %edi          # i = 0
        mov %r13, %r9
        and $-4, %r9            # vector part of nl
        vbroadcastsd %xmm7, %ymm1

.L2row:
        # D row[j] *= beta for j < nl, vectorized
        xor %eax, %eax
.L2svec:
        cmp %r9, %rax
        jae .L2stail
        vmovupd (%rbx,%rax,8), %ymm2
        vmulpd %ymm1, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rax,8)
        add $4, %rax
        jmp .L2svec
.L2stail:
        mov %r9, %rcx
.L2st:
        cmp %r13, %rcx
        jae .L2sdone
        vmovsd (%rbx,%rcx,8), %xmm2
        mulsd %xmm7, %xmm2
        vmovsd %xmm2, (%rbx,%rcx,8)
        inc %rcx
        jmp .L2st
.L2sdone:
        lea (%rdx,%r12,8), %r11 # end of tmp row
.L2k:
        # t = tmp[i][k], broadcast to vector lanes
        vmovsd (%rdx), %xmm3
        add $8, %rdx
        vbroadcastsd %xmm3, %ymm3
        # D row[j] += t * C[k][j] for j in [0, floor(nl/4)*4)
        xor %eax, %eax
.L2jvec:
        cmp %r9, %rax
        jae .L2jtail
        vmovupd (%rbx,%rax,8), %ymm2
        vmovupd (%rsi,%rax,8), %ymm4
        vmulpd %ymm3, %ymm4, %ymm4
        vaddpd %ymm4, %ymm2, %ymm2
        vmovupd %ymm2, (%rbx,%rax,8)
        add $4, %rax
        jmp .L2jvec
.L2jtail:                       # scalar remainder
        mov %r9, %rcx
.L2jt:
        cmp %r13, %rcx
        jae .L2jdone
        vmovsd (%rbx,%rcx,8), %xmm2
        vmovsd (%rsi,%rcx,8), %xmm4
        mulsd %xmm3, %xmm4
        addsd %xmm4, %xmm2
        vmovsd %xmm2, (%rbx,%rcx,8)
        inc %rcx
        jmp .L2jt
.L2jdone:
        lea (%rsi,%r13,8), %rsi # next C row
        cmp %r11, %rdx
        jb .L2k
.L2kend:
        lea (%rbx,%r13,8), %rbx # next D row
        inc %rdi
        cmp %r14, %rdi
        jb .L2row

        vzeroupper
        add $32, %rsp
        pop %r14
        pop %r13
        pop %r12
        pop %rbx
        pop %rbp
        ret
        .size mm2, .-mm2
