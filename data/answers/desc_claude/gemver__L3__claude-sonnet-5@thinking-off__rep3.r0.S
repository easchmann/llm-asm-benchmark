.text
.globl gemver
.type gemver,@function

# void gemver(long n, double alpha, double beta, double *A,
#             const double *u1, const double *v1, const double *u2, const double *v2,
#             double *w, double *x, const double *y, const double *z)
#
# Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j]
# Step 2: x[i]    += beta * sum_j( A[j][i] * y[j] ) + z[i]
# Step 3: w[i]    += alpha * sum_j( A[i][j] * x[j] )
#
# Spill slot layout (offsets from the spill-area base pointer kept in %rbx):
#   0:n  8:A  16:u1  24:v1  32:u2  40:v2  48:w  56:x  64:y  72:z  80:alpha  88:beta

gemver:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    sub     $104, %rsp           # spill area (96 bytes used + 8 padding); keeps 16B alignment

    mov     %rsp, %rbx           # rbx = spill-area base pointer (persistent for whole function)

    mov     %rdi, 0(%rbx)        # n
    mov     %rsi, 8(%rbx)        # A
    mov     %rdx, 16(%rbx)       # u1
    mov     %rcx, 24(%rbx)       # v1
    mov     %r8,  32(%rbx)       # u2
    mov     %r9,  40(%rbx)       # v2
    mov     16(%rbp), %rax
    mov     %rax, 48(%rbx)       # w
    mov     24(%rbp), %rax
    mov     %rax, 56(%rbx)       # x
    mov     32(%rbp), %rax
    mov     %rax, 64(%rbx)       # y
    mov     40(%rbp), %rax
    mov     %rax, 72(%rbx)       # z
    movsd   %xmm0, 80(%rbx)      # alpha
    movsd   %xmm1, 88(%rbx)      # beta

    mov     0(%rbx), %r15        # n  (persistent for whole function)
    test    %r15, %r15
    jle     .Lepilogue

    # ---- allocate & zero temp accumulator buffer tmp[0..n) (padded to mult of 4) ----
    mov     %r15, %rax
    add     $3, %rax
    and     $-4, %rax             # padded count
    mov     %rax, %r14            # r14 = padded count (persistent until zeroing done)
    shl     $3, %rax              # bytes
    sub     %rax, %rsp
    and     $-32, %rsp
    mov     %rsp, %r13            # r13 = tmp buffer base pointer (persistent for whole function)

    vxorpd  %ymm0, %ymm0, %ymm0
    xor     %rcx, %rcx
.Lzero_loop:
    cmp     %r14, %rcx
    jge     .Lzero_done
    vmovupd %ymm0, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .Lzero_loop
.Lzero_done:

    # ================= Step 1: A[i][j] += u1[i]*v1[j] + u2[i]*v2[j] =================
    mov     8(%rbx), %r12         # A
    mov     16(%rbx), %rdx        # u1   (rdx free: not persistent elsewhere right now)
    mov     24(%rbx), %rsi        # v1
    mov     32(%rbx), %rdi        # u2
    mov     40(%rbx), %r9         # v2

    xor     %r8, %r8               # i = 0 (outer loop index)
.Lstep1_row:
    cmp     %r15, %r8
    jge     .Lstep2

    vbroadcastsd (%rdx,%r8,8), %ymm0     # u1[i]
    vbroadcastsd (%rdi,%r8,8), %ymm1     # u2[i]

    mov     %r8, %rax
    imul    %r15, %rax
    lea     (%r12,%rax,8), %r10          # r10 = &A[i*n]  (row base; r10 free here, x not needed yet)

    xor     %rcx, %rcx                   # j = 0 (inner loop index)
.Lstep1_col_vec:
    lea     4(%rcx), %rax                 # rax = j+4 (scratch only)
    cmp     %r15, %rax
    jg      .Lstep1_col_tail
    vmovupd (%rsi,%rcx,8), %ymm2          # v1[j..j+3]
    vmovupd (%r9,%rcx,8), %ymm3           # v2[j..j+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vmulpd  %ymm1, %ymm3, %ymm3
    vaddpd  %ymm2, %ymm3, %ymm2
    vmovupd (%r10,%rcx,8), %ymm4
    vaddpd  %ymm2, %ymm4, %ymm4
    vmovupd %ymm4, (%r10,%rcx,8)
    add     $4, %rcx
    jmp     .Lstep1_col_vec
.Lstep1_col_tail:
    cmp     %r15, %rcx
    jge     .Lstep1_row_next
    movsd   (%rsi,%rcx,8), %xmm2
    movsd   (%r9,%rcx,8), %xmm3
    mulsd   %xmm0, %xmm2
    mulsd   %xmm1, %xmm3
    addsd   %xmm3, %xmm2
    movsd   (%r10,%rcx,8), %xmm4
    addsd   %xmm2, %xmm4
    movsd   %xmm4, (%r10,%rcx,8)
    inc     %rcx
    jmp     .Lstep1_col_tail
.Lstep1_row_next:
    inc     %r8
    jmp     .Lstep1_row

    # ================= Step 2: tmp[i] = sum_j A[j][i]*y[j];  x[i] += beta*tmp[i] + z[i] =================
.Lstep2:
    mov     8(%rbx), %r12          # A
    mov     64(%rbx), %rdx         # y
    mov     56(%rbx), %rsi         # x
    mov     72(%rbx), %rdi         # z
    movsd   88(%rbx), %xmm9        # beta

    xor     %r8, %r8                # j = 0 (row of A)
.Lstep2_row:
    cmp     %r15, %r8
    jge     .Lstep2_apply

    vbroadcastsd (%rdx,%r8,8), %ymm0    # y[j]
    movsd   (%rdx,%r8,8), %xmm10        # y[j] scalar

    mov     %r8, %rax
    imul    %r15, %rax
    lea     (%r12,%rax,8), %r10          # r10 = &A[j*n]

    xor     %rcx, %rcx                   # i = 0
.Lstep2_col_vec:
    lea     4(%rcx), %rax
    cmp     %r15, %rax
    jg      .Lstep2_col_tail
    vmovupd (%r10,%rcx,8), %ymm2         # A[j][i..i+3]
    vmulpd  %ymm0, %ymm2, %ymm2
    vmovupd (%r13,%rcx,8), %ymm3         # tmp[i..i+3]
    vaddpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%r13,%rcx,8)
    add     $4, %rcx
    jmp     .Lstep2_col_vec
.Lstep2_col_tail:
    cmp     %r15, %rcx
    jge     .Lstep2_row_next
    movsd   (%r10,%rcx,8), %xmm2
    mulsd   %xmm10, %xmm2
    movsd   (%r13,%rcx,8), %xmm3
    addsd   %xmm2, %xmm3
    movsd   %xmm3, (%r13,%rcx,8)
    inc     %rcx
    jmp     .Lstep2_col_tail
.Lstep2_row_next:
    inc     %r8
    jmp     .Lstep2_row

.Lstep2_apply:
    # x[i] += beta * tmp[i] + z[i]
    xor     %rcx, %rcx
.Lstep2_apply_vec:
    lea     4(%rcx), %rax
    cmp     %r15, %rax
    jg      .Lstep2_apply_tail
    vbroadcastsd %xmm9, %ymm1
    vmovupd (%r13,%rcx,8), %ymm0          # tmp[i..i+3]
    vmulpd  %ymm1, %ymm0, %ymm0
    vmovupd (%rdi,%rcx,8), %ymm2          # z[i..i+3]
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd (%rsi,%rcx,8), %ymm3          # x[i..i+3]
    vaddpd  %ymm0, %ymm3, %ymm3
    vmovupd %ymm3, (%rsi,%rcx,8)
    add     $4, %rcx
    jmp     .Lstep2_apply_vec
.Lstep2_apply_tail:
    cmp     %r15, %rcx
    jge     .Lstep3
    movsd   (%r13,%rcx,8), %xmm0
    mulsd   %xmm9, %xmm0
    addsd   (%rdi,%rcx,8), %xmm0
    addsd   (%rsi,%rcx,8), %xmm0
    movsd   %xmm0, (%rsi,%rcx,8)
    inc     %rcx
    jmp     .Lstep2_apply_tail

    # ================= Step 3: w[i] += alpha * sum_j A[i][j]*x[j] =================
.Lstep3:
    mov     8(%rbx), %r12          # A
    mov     56(%rbx), %rsi         # x
    mov     48(%rbx), %rdi         # w
    movsd   80(%rbx), %xmm8        # alpha

    xor     %r8, %r8                # i = 0
.Lstep3_row:
    cmp     %r15, %r8
    jge     .Lepilogue

    vxorpd  %ymm4, %ymm4, %ymm4     # vector accumulator
    xorpd   %xmm5, %xmm5            # scalar tail accumulator

    mov     %r8, %rax
    imul    %r15, %rax
    lea     (%r12,%rax,8), %r10     # r10 = &A[i*n]

    xor     %rcx, %rcx              # j = 0
.Lstep3_col_vec:
    lea     4(%rcx), %rax
    cmp     %r15, %rax
    jg      .Lstep3_col_tail
    vmovupd (%r10,%rcx,8), %ymm0    # A[i][j..j+3]
    vmovupd (%rsi,%rcx,8), %ymm1    # x[j..j+3]
    vmulpd  %ymm0, %ymm1, %ymm0
    vaddpd  %ymm0, %ymm4, %ymm4
    add     $4, %rcx
    jmp     .Lstep3_col_vec
.Lstep3_col_tail:
    cmp     %r15, %rcx
    jge     .Lstep3_reduce
    movsd   (%r10,%rcx,8), %xmm0
    movsd   (%rsi,%rcx,8), %xmm1
    mulsd   %xmm1, %xmm0
    addsd   %xmm0, %xmm5
    inc     %rcx
    jmp     .Lstep3_col_tail
.Lstep3_reduce:
    vextractf128 $1, %ymm4, %xmm6
    vaddpd  %xmm6, %xmm4, %xmm4       # xmm4 = [a0+a2, a1+a3]
    haddpd  %xmm4, %xmm4              # xmm4[0] = a0+a1+a2+a3
    addsd   %xmm4, %xmm5

    mulsd   %xmm8, %xmm5
    addsd   (%rdi,%r8,8), %xmm5
    movsd   %xmm5, (%rdi,%r8,8)

    inc     %r8
    jmp     .Lstep3_row

.Lepilogue:
    mov     %rbp, %rsp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
