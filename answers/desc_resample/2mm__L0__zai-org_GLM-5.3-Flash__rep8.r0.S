# mm2:  tmp = alpha * A * B        (ni x nk) * (nk x nj) -> (ni x nj)
#        D    = beta  * D + tmp * C (ni x nj) * (nj x nl) -> (ni x nl)
#
# void mm2(long ni, long nj, long nk, long nl, double alpha, double beta,
#          double *tmp, const double *A, const double *B, const double *C,
#          double *D)
#
# GNU assembler, AT&T syntax, x86-64 System V.  Uses AVX/AVX2 (no AVX-512).
#
# Strategy: both stages are computed as sequences of rank-1 (axpy) updates so
# that the innermost loop streams over contiguous memory:
#   stage 1: tmp_row_i = sum_k (alpha*A[i][k]) * B_row_k
#   stage 2: D_row_i = beta * D_row_i;  D_row_i += tmp[i][k] * C_row_k
# Vector kernels use 4-wide (256-bit) double loops with scalar tails; the
# summation order per output element matches the reference C code.

        .text
        .globl  mm2
        .type   mm2, @function
mm2:
        push    %rbp
        push    %rbx
        push    %r12
        push    %r13
        push    %r14
        push    %r15
        sub     $32, %rsp

# Register map:
#   rbx = tmp (current row)      rbp = A (current row)
#   r12 = B (current row)        r13 = C base
#   r14 = D (current row)        r15 = nj
#   rdi = nl    rcx = nk / loop counter   rsi = row loop counter
#   rax = 8*nj (row stride)      rdx = scratch pointer
#   r8/r9/r10/r11 = inner-loop pointers/counters
#   xmm0 = alpha   xmm1 = beta   xmm15 = zero vector
# Stack locals: 0(%rsp)=ni  8(%rsp)=8*nk  16(%rsp)=8*nl

        mov     %r8, %rbx                 # tmp
        mov     %r9, %rbp                 # A
        mov     88(%rsp), %r12            # B   (stack arg 7; 6 pushes + 32 locals)
        mov     96(%rsp), %r13            # C
        mov     104(%rsp), %r14           # D
        mov     %rsi, 0(%rsp)             # ni
        mov     %rcx, %rax
        shl     $3, %rax
        mov     %rax, 8(%rsp)             # 8*nk
        mov     %rdi, %rax
        shl     $3, %rax
        mov     %rax, 16(%rsp)            # 8*nl
        mov     %rdx, %r15                # nj
        vxorpd  %ymm15, %ymm15, %ymm15
        mov     %r15, %rax
        shl     $3, %rax                  # rax = 8*nj (B/tmp row stride)
        mov     0(%rsp), %rsi             # i = ni

# ---------------------------------------------------------------- stage 1
.Li1:   # ---- zero tmp row i (nj entries at [rbx]) ----
        mov     %r15, %r10
        mov     %rbx, %r9
        cmp     $4, %r10
        jb      .Lz1t
.Lz1v:  vmovupd %ymm15, (%r9)
        add     $32, %r9
        sub     $4, %r10
        cmp     $4, %r10
        jae     .Lz1v
.Lz1t:  test    %r10, %r10
        je      .Lz1d
.Lz1l:  vmovsd  %xmm15, (%r9)
        add     $8, %r9
        dec     %r10
        jnz     .Lz1l
.Lz1d:  # ---- k loop: axpy (alpha*A[i][k]) * B_row_k onto tmp_row_i ----
        mov     %rbx, %r11                # r11 = tmp row write pointer
        mov     %rbp, %rdx                # rdx = A[i][k] pointer
        test    %rcx, %rcx
        je      .Lrow1done
.Lk1:   vmovsd  (%rdx), %xmm5             # A[i][k]
        vmulsd  %xmm0, %xmm5, %xmm5       # alpha * A[i][k]
        vbroadcastsd %xmm5, %ymm2
        mov     %r15, %r10                # count = nj
        mov     %r12, %r9                 # B row: B + k*nj
        cmp     $4, %r10
        jb      .Lax1t
.Lax1v: vmovupd (%r9), %ymm3             # B[k][j..j+3]
        vmulpd  %ymm2, %ymm3, %ymm3
        vaddpd  (%r11), %ymm3, %ymm3     # tmp[base+j..] +=
        vmovupd %ymm3, (%r11)
        add     $32, %r9
        add     $32, %r11
        sub     $4, %r10
        cmp     $4, %r10
        jae     .Lax1v
.Lax1t: test    %r10, %r10
        je      .Lax1d
.Lax1l: vmovsd  (%r9), %xmm3             # scalar tail
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r11), %xmm3, %xmm3
        vmovsd  %xmm3, (%r11)
        add     $8, %r9
        add     $8, %r11
        dec     %r10
        jnz     .Lax1l
.Lax1d: add     $8, %rdx                  # next A element
        add     %rax, %r12                # next B row
        dec     %rcx
        jnz     .Lk1
.Lrow1done:
        add     8(%rsp), %rbp             # next A row
        add     %rax, %rbx                # next tmp row
        dec     %rsi
        jnz     .Li1

# ---------------------------------------------------------------- stage 2
        # rewind tmp pointer: it advanced by ni * (8*nj)
        mov     0(%rsp), %rdx
        imul    %r15, %rdx
        shl     $3, %rdx
        sub     %rdx, %rbx                # rbx = tmp base again
        mov     0(%rsp), %rsi             # i = ni
.Li2:   # ---- scale D row by beta ----
        mov     %r14, %r9
        mov     %rdi, %r10                # count = nl
        cmp     $4, %r10
        jb      .Ls2t
.Ls2v:  vmovupd (%r9), %ymm3
        vmulpd  %ymm1, %ymm3, %ymm3
        vmovupd %ymm3, (%r9)
        add     $32, %r9
        sub     $4, %r10
        cmp     $4, %r10
        jae     .Ls2v
.Ls2t:  test    %r10, %r10
        je      .Ls2d
.Ls2l:  vmovsd  (%r9), %xmm3
        vmulsd  %xmm1, %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)
        add     $8, %r9
        dec     %r10
        jnz     .Ls2l
.Ls2d:  # ---- k loop: axpy tmp[i][k] * C_row_k onto D_row_i (starts *= beta) ----
        mov     %r15, %rcx                # k = nj
        mov     %r13, %r11                # r11 = C + k*nl
.Lk2:   vmovsd  (%rbx), %xmm5             # tmp[i][k]
        vbroadcastsd %xmm5, %ymm2
        mov     %r11, %r8                 # C row pointer
        mov     %r14, %r9                 # D row pointer
        mov     %rdi, %r10                # count = nl
        cmp     $4, %r10
        jb      .La2t
.La2v:  vmovupd (%r9), %ymm3             # D[i][j..j+3]
        vmovupd (%r8), %ymm4             # C[k][j..j+3]
        vmulpd  %ymm2, %ymm4, %ymm4
        vaddpd  %ymm4, %ymm3, %ymm3
        vmovupd %ymm3, (%r9)
        add     $32, %r9
        add     $32, %r8
        sub     $4, %r10
        cmp     $4, %r10
        jae     .La2v
.La2t:  test    %r10, %r10
        je      .La2d
.La2l:  vmovsd  (%r8), %xmm3             # scalar tail
        vmulsd  %xmm2, %xmm3, %xmm3
        vaddsd  (%r9), %xmm3, %xmm3
        vmovsd  %xmm3, (%r9)
        add     $8, %r8
        add     $8, %r9
        dec     %r10
        jnz     .La2l
.La2d:  add     16(%rsp), %r11            # next C row
        add     $8, %rbx                  # next tmp element
        dec     %rcx
        jnz     .Lk2
        add     16(%rsp), %r14            # next D row
        dec     %rsi
        jnz     .Li2

        vzeroupper
        add     $32, %rsp
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbx
        pop     %rbp
        ret
        .size   mm2, .-mm2
