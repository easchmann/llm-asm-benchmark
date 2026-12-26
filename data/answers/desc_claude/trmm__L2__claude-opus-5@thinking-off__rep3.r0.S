    .text
    .globl  trmm
    .type   trmm, @function

#==============================================================================
# void trmm(long m, long n, double alpha, const double *A, double *B)
#   rdi=m  rsi=n  xmm0=alpha  rdx=A  rcx=B
#
# B = alpha * A^T * B,  A m x m unit lower triangular, B m x n, both row major.
#
#   B(i,j) = alpha * ( B(i,j) + sum_{k=i+1}^{m-1} A(k,i) * B(k,j) )
#
# Rows are produced in increasing i.  Row i reads only input rows i+1..m-1,
# which have not been written yet, so the transform is done in place.
#
# Persistent registers:
#   r8 =m   r9 =n   r10=A   r11=B
#   r12=n*8 (B row stride)  r13=m*8 (A column step)
#   r14=i   r15=&B[i*n]     rbx=kcount=m-1-i
#   rbp=&A[(i+1)*m+i]       ymm15=alpha in all lanes
# Scratch: rax rcx rdx rsi rdi
#==============================================================================

trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    vbroadcastsd %xmm0, %ymm15

    mov     %rdi, %r8
    mov     %rsi, %r9
    mov     %rdx, %r10
    mov     %rcx, %r11

    lea     0(,%r9,8), %r12
    lea     0(,%r8,8), %r13

    xor     %r14, %r14
    mov     %r11, %r15

#------------------------------------------------------------------- row loop
.Lrow:
    mov     %r8, %rbx
    sub     %r14, %rbx
    dec     %rbx                      # kcount = m-1-i  (>=0)

    # rbp = &A[(i+1)*m + i]
    mov     %r14, %rax
    inc     %rax
    imul    %r13, %rax
    add     %r10, %rax
    lea     (%rax,%r14,8), %rbp

    xor     %rdi, %rdi                # j = 0 (element index)
    mov     %r9, %rsi                 # columns remaining

#--- 32 columns per pass: 8 YMM accumulators ---------------------------------
.L32:
    cmp     $32, %rsi
    jl      .L16

    lea     (%r15,%rdi,8), %rax       # &B[i*n+j]
    vmovupd   0(%rax), %ymm0
    vmovupd  32(%rax), %ymm1
    vmovupd  64(%rax), %ymm2
    vmovupd  96(%rax), %ymm3
    vmovupd 128(%rax), %ymm4
    vmovupd 160(%rax), %ymm5
    vmovupd 192(%rax), %ymm6
    vmovupd 224(%rax), %ymm7

    mov     %rbx, %rcx                # k counter
    test    %rcx, %rcx
    jz      .L32done
    mov     %rbp, %rdx                # A column cursor
    lea     (%r15,%r12), %rax
    lea     (%rax,%rdi,8), %rax       # &B[(i+1)*n + j]
.L32k:
    vbroadcastsd (%rdx), %ymm8
    vmulpd    0(%rax), %ymm8, %ymm9
    vaddpd   %ymm9, %ymm0, %ymm0
    vmulpd   32(%rax), %ymm8, %ymm10
    vaddpd   %ymm10, %ymm1, %ymm1
    vmulpd   64(%rax), %ymm8, %ymm11
    vaddpd   %ymm11, %ymm2, %ymm2
    vmulpd   96(%rax), %ymm8, %ymm12
    vaddpd   %ymm12, %ymm3, %ymm3
    vmulpd  128(%rax), %ymm8, %ymm9
    vaddpd   %ymm9, %ymm4, %ymm4
    vmulpd  160(%rax), %ymm8, %ymm10
    vaddpd   %ymm10, %ymm5, %ymm5
    vmulpd  192(%rax), %ymm8, %ymm11
    vaddpd   %ymm11, %ymm6, %ymm6
    vmulpd  224(%rax), %ymm8, %ymm12
    vaddpd   %ymm12, %ymm7, %ymm7
    add     %r13, %rdx                # next A row (same column)
    add     %r12, %rax                # next B row
    dec     %rcx
    jnz     .L32k
.L32done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    vmulpd  %ymm15, %ymm4, %ymm4
    vmulpd  %ymm15, %ymm5, %ymm5
    vmulpd  %ymm15, %ymm6, %ymm6
    vmulpd  %ymm15, %ymm7, %ymm7
    lea     (%r15,%rdi,8), %rax
    vmovupd %ymm0,   0(%rax)
    vmovupd %ymm1,  32(%rax)
    vmovupd %ymm2,  64(%rax)
    vmovupd %ymm3,  96(%rax)
    vmovupd %ymm4, 128(%rax)
    vmovupd %ymm5, 160(%rax)
    vmovupd %ymm6, 192(%rax)
    vmovupd %ymm7, 224(%rax)
    add     $32, %rdi
    sub     $32, %rsi
    jmp     .L32

#--- 16 columns: 4 YMM accumulators ------------------------------------------
.L16:
    cmp     $16, %rsi
    jl      .L8

    lea     (%r15,%rdi,8), %rax
    vmovupd   0(%rax), %ymm0
    vmovupd  32(%rax), %ymm1
    vmovupd  64(%rax), %ymm2
    vmovupd  96(%rax), %ymm3

    mov     %rbx, %rcx
    test    %rcx, %rcx
    jz      .L16done
    mov     %rbp, %rdx
    lea     (%r15,%r12), %rax
    lea     (%rax,%rdi,8), %rax
.L16k:
    vbroadcastsd (%rdx), %ymm8
    vmulpd    0(%rax), %ymm8, %ymm9
    vaddpd   %ymm9, %ymm0, %ymm0
    vmulpd   32(%rax), %ymm8, %ymm10
    vaddpd   %ymm10, %ymm1, %ymm1
    vmulpd   64(%rax), %ymm8, %ymm11
    vaddpd   %ymm11, %ymm2, %ymm2
    vmulpd   96(%rax), %ymm8, %ymm12
    vaddpd   %ymm12, %ymm3, %ymm3
    add     %r13, %rdx
    add     %r12, %rax
    dec     %rcx
    jnz     .L16k
.L16done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    vmulpd  %ymm15, %ymm2, %ymm2
    vmulpd  %ymm15, %ymm3, %ymm3
    lea     (%r15,%rdi,8), %rax
    vmovupd %ymm0,  0(%rax)
    vmovupd %ymm1, 32(%rax)
    vmovupd %ymm2, 64(%rax)
    vmovupd %ymm3, 96(%rax)
    add     $16, %rdi
    sub     $16, %rsi

#--- 8 columns: 2 YMM accumulators -------------------------------------------
.L8:
    cmp     $8, %rsi
    jl      .L4

    lea     (%r15,%rdi,8), %rax
    vmovupd   0(%rax), %ymm0
    vmovupd  32(%rax), %ymm1

    mov     %rbx, %rcx
    test    %rcx, %rcx
    jz      .L8done
    mov     %rbp, %rdx
    lea     (%r15,%r12), %rax
    lea     (%rax,%rdi,8), %rax
.L8k:
    vbroadcastsd (%rdx), %ymm8
    vmulpd    0(%rax), %ymm8, %ymm9
    vaddpd   %ymm9, %ymm0, %ymm0
    vmulpd   32(%rax), %ymm8, %ymm10
    vaddpd   %ymm10, %ymm1, %ymm1
    add     %r13, %rdx
    add     %r12, %rax
    dec     %rcx
    jnz     .L8k
.L8done:
    vmulpd  %ymm15, %ymm0, %ymm0
    vmulpd  %ymm15, %ymm1, %ymm1
    lea     (%r15,%rdi,8), %rax
    vmovupd %ymm0,  0(%rax)
    vmovupd %ymm1, 32(%rax)
    add     $8, %rdi
    sub     $8, %rsi

#--- 4 columns: 1 YMM accumulator --------------------------------------------
.L4:
    cmp     $4, %rsi
    jl      .L1

    lea     (%r15,%rdi,8), %rax
    vmovupd (%rax), %ymm0

    mov     %rbx, %rcx
    test    %rcx, %rcx
    jz      .L4done
    mov     %rbp, %rdx
    lea     (%r15,%r12), %rax
    lea     (%rax,%rdi,8), %rax
.L4k:
    vbroadcastsd (%rdx), %ymm8
    vmulpd  (%rax), %ymm8, %ymm9
    vaddpd  %ymm9, %ymm0, %ymm0
    add     %r13, %rdx
    add     %r12, %rax
    dec     %rcx
    jnz     .L4k
.L4done:
    vmulpd  %ymm15, %ymm0, %ymm0
    lea     (%r15,%rdi,8), %rax
    vmovupd %ymm0, (%rax)
    add     $4, %rdi
    sub     $4, %rsi

#--- scalar remainder (0..3 columns) -----------------------------------------
.L1:
    test    %rsi, %rsi
    jz      .Lrow_next
.L1col:
    lea     (%r15,%rdi,8), %rax
    vmovsd  (%rax), %xmm0

    mov     %rbx, %rcx
    test    %rcx, %rcx
    jz      .L1done
    mov     %rbp, %rdx
    lea     (%r15,%r12), %rax
    lea     (%rax,%rdi,8), %rax
.L1k:
    vmovsd  (%rdx), %xmm8
    vmulsd  (%rax), %xmm8, %xmm9
    vaddsd  %xmm9, %xmm0, %xmm0
    add     %r13, %rdx
    add     %r12, %rax
    dec     %rcx
    jnz     .L1k
.L1done:
    vmulsd  %xmm15, %xmm0, %xmm0
    lea     (%r15,%rdi,8), %rax
    vmovsd  %xmm0, (%rax)
    inc     %rdi
    dec     %rsi
    jnz     .L1col

#------------------------------------------------------------------ next row
.Lrow_next:
    add     %r12, %r15                # &B[(i+1)*n]
    inc     %r14
    cmp     %r8, %r14
    jl      .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size   trmm, .-trmm
    .section .note.GNU-stack,"",@progbits
