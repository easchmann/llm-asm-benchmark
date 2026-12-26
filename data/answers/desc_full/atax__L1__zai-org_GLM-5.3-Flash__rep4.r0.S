# void atax(long m, long n, const double *A, const double *x,
#           double *y, double *tmp)
#
# System V AMD64 args: rdi=m, rsi=n, rdx=A, rcx=x, r8=y, r9=tmp
#
# Computes:
#   y[0..n-1] = 0
#   for i in 0..m-1:
#       tmp[i] = sum_j A[i][j] * x[j]
#       for j in 0..n-1:
#           y[j] += A[i][j] * tmp[i]

    .text
    .globl  atax
    .p2align 4

atax:
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # ---- set up persistent registers ----
    mov     %rsi, %r12          # r12 = n
    mov     %rcx, %r13          # r13 = x
    mov     %r8,  %r14          # r14 = y
    mov     %r9,  %r15          # r15 = tmp (advances one element per row)
    mov     %rdx, %rbp          # rbp = current row pointer of A

    # ---- zero y[0..n-1] ----
    vxorpd  %xmm0, %xmm0, %xmm0
    mov     %r14, %rax          # rax = y
    mov     %r12, %rcx          # rcx = n
.Lzero:
    vmovsd  %xmm0, (%rax)
    add     $8, %rax
    dec     %rcx
    jnz     .Lzero

    # ---- main loop over rows, countdown in r10 ----
    mov     %rdi, %r10          # r10 = m
.Lrow:
    # ---- dot product: tmp[i] = sum_j A[i][j] * x[j] ----
    mov     %rbp, %rax          # rax = row pointer
    vxorpd  %ymm0, %ymm0, %ymm0 # vector accumulator (4 lanes)
    vxorpd  %xmm7, %xmm7, %xmm7 # scalar accumulator for the tail
    mov     %r12, %r11          # r11 = j counter = n
    mov     %r13, %rsi          # rsi = x pointer
.Ldot_vec:
    cmp     $4, %r11
    jb      .Ldot_tail
    vmovupd (%rax), %ymm1       # A[i][j..j+3]
    vmovupd (%rsi), %ymm2       # x[j..j+3]
    vfmadd231pd %ymm1, %ymm2, %ymm0   # acc += A * x
    add     $32, %rax
    add     $32, %rsi
    sub     $4, %r11
    jmp     .Ldot_vec
.Ldot_tail:
    test    %r11, %r11
    je      .Ldot_done
    vmovsd  (%rax), %xmm1
    vmovsd  (%rsi), %xmm2
    vfmadd231sd %xmm1, %xmm2, %xmm7   # acc += A * x
    add     $8, %rax
    add     $8, %rsi
    dec     %r11
    jmp     .Ldot_tail
.Ldot_done:
    # horizontal sum of the 4-lane accumulator (AVX/AVX2 only)
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0 # lanes: s0+s2, s1+s3
    vhaddpd %xmm0, %xmm0, %xmm0 # low lane: (s0+s2)+(s1+s3) = total
    vaddsd  %xmm7, %xmm0, %xmm0 # add the scalar tail
    vmovsd  %xmm0, (%r15)       # tmp[i] = dot
    add     $8, %r15            # advance tmp
    vbroadcastsd %xmm0, %ymm2   # ymm2 = tmp[i] broadcast

    # ---- y update: y[j] += A[i][j] * tmp[i] ----
    mov     %r14, %rcx          # rcx = y pointer
    mov     %r12, %r11          # r11 = j counter = n
.Ly_vec:
    cmp     $4, %r11
    jb      .Ly_tail
    vmovupd (%rbp), %ymm3       # A[i][j..j+3]
    vmovupd (%rcx), %ymm4       # y[j..j+3]
    vfmadd231pd %ymm3, %ymm2, %ymm4   # y += A * tmp[i]
    vmovupd %ymm4, (%rcx)
    add     $32, %rbp
    add     $32, %rcx
    sub     $4, %r11
    jmp     .Ly_vec
.Ly_tail:
    test    %r11, %r11
    je      .Ly_done
    vmovsd  (%rbp), %xmm3
    vmovsd  (%rcx), %xmm4
    vfmadd231sd %xmm3, %xmm2, %xmm4   # y += A * tmp[i]
    vmovsd  %xmm4, (%rcx)
    add     $8, %rbp
    add     $8, %rcx
    dec     %r11
    jmp     .Ly_tail
.Ly_done:
    dec     %r10
    jnz     .Lrow

    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    ret
