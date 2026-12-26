    .text
    .globl cholesky
    .type cholesky, @function

// long cholesky(long n, double *A)
//   rdi = n, rsi = A
//
// Left-looking row-by-row Cholesky:
//   for i = 0 .. n-1:
//       for j = 0 .. i-1:
//           s = A[i*n+j] - dot(row_i[0..j-1], row_j[0..j-1])
//           A[i*n+j] = s / A[j*n+j]
//       s = A[i*n+i] - sumsq(row_i[0..i-1])
//       if s is not positive, return i+1
//       A[i*n+i] = sqrt(s)
//   return 0

cholesky:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12              // n
    mov     %rsi, %r13              // A
    test    %r12, %r12
    jle     .Lok                    // defensive: n <= 0 -> return 0

    lea     0(,%r12,8), %r14        // rowbytes = n * 8

    xor     %rbx, %rbx              // i = 0
    mov     %r13, %r15              // rowi = A

.Louter:
    test    %rbx, %rbx
    jz      .Ldiag

    xor     %r8, %r8                // j = 0
    mov     %r13, %r9               // rowj = A

.Linner:
    //------------------------------------------------------
    // xmm0 = dot( rowi[0..j-1], rowj[0..j-1] )
    //------------------------------------------------------
    mov     %r8, %r10
    shl     $3, %r10                // total bytes = j*8
    xor     %rax, %rax              // byte offset

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    mov     %r10, %rdx
    and     $-64, %rdx              // bytes handled by the 8-wide loop
    jz      .Ldot4pre

.Ldot8:
    vmovupd (%r15,%rax), %ymm2
    vmovupd (%r9,%rax), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r15,%rax), %ymm4
    vmovupd 32(%r9,%rax), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm1, %ymm1
    add     $64, %rax
    cmp     %rdx, %rax
    jb      .Ldot8

.Ldot4pre:
    vaddpd  %ymm1, %ymm0, %ymm0

    mov     %r10, %rdx
    sub     %rax, %rdx
    cmp     $32, %rdx
    jb      .Ldot1pre
.Ldot4:
    vmovupd (%r15,%rax), %ymm2
    vmovupd (%r9,%rax), %ymm3
    vmulpd  %ymm3, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rax
    mov     %r10, %rdx
    sub     %rax, %rdx
    cmp     $32, %rdx
    jae     .Ldot4

.Ldot1pre:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    cmp     %r10, %rax
    jae     .Ldot_done
.Ldot1:
    vmovsd  (%r15,%rax), %xmm2
    vmovsd  (%r9,%rax), %xmm3
    vmulsd  %xmm3, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rax
    cmp     %r10, %rax
    jb      .Ldot1

.Ldot_done:
    vmovsd  (%r15,%r8,8), %xmm1     // A[i][j]
    vsubsd  %xmm0, %xmm1, %xmm1     // s = A[i][j] - dot
    vmovsd  (%r9,%r8,8), %xmm2      // A[j][j] = L[j][j]
    vdivsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%r8,8)

    inc     %r8
    add     %r14, %r9
    cmp     %rbx, %r8
    jb      .Linner

.Ldiag:
    //------------------------------------------------------
    // xmm0 = sum of squares of rowi[0..i-1]
    //------------------------------------------------------
    mov     %rbx, %r10
    shl     $3, %r10                // total bytes = i*8
    xor     %rax, %rax

    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm1, %xmm1, %xmm1

    mov     %r10, %rdx
    and     $-64, %rdx
    jz      .Lsq4pre

.Lsq8:
    vmovupd (%r15,%rax), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    vmovupd 32(%r15,%rax), %ymm3
    vmulpd  %ymm3, %ymm3, %ymm3
    vaddpd  %ymm3, %ymm1, %ymm1
    add     $64, %rax
    cmp     %rdx, %rax
    jb      .Lsq8

.Lsq4pre:
    vaddpd  %ymm1, %ymm0, %ymm0

    mov     %r10, %rdx
    sub     %rax, %rdx
    cmp     $32, %rdx
    jb      .Lsq1pre
.Lsq4:
    vmovupd (%r15,%rax), %ymm2
    vmulpd  %ymm2, %ymm2, %ymm2
    vaddpd  %ymm2, %ymm0, %ymm0
    add     $32, %rax
    mov     %r10, %rdx
    sub     %rax, %rdx
    cmp     $32, %rdx
    jae     .Lsq4

.Lsq1pre:
    vextractf128 $1, %ymm0, %xmm2
    vaddpd  %xmm2, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0

    cmp     %r10, %rax
    jae     .Lsq_done
.Lsq1:
    vmovsd  (%r15,%rax), %xmm2
    vmulsd  %xmm2, %xmm2, %xmm2
    vaddsd  %xmm2, %xmm0, %xmm0
    add     $8, %rax
    cmp     %r10, %rax
    jb      .Lsq1

.Lsq_done:
    vmovsd  (%r15,%rbx,8), %xmm1    // A[i][i]
    vsubsd  %xmm0, %xmm1, %xmm1     // s

    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1            // s <= 0 or NaN -> jbe
    jbe     .Lfail

    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r15,%rbx,8)

    inc     %rbx
    add     %r14, %r15
    cmp     %r12, %rbx
    jb      .Louter

.Lok:
    xor     %eax, %eax
    jmp     .Ldone

.Lfail:
    lea     1(%rbx), %rax

.Ldone:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
