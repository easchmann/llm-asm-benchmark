    .text
    .globl cholesky
    .type cholesky, @function

// long cholesky(long n, double *A)
//   rdi = n, rsi = A
//
// Cholesky-Banachiewicz (row-wise):
//   for i = 0 .. n-1:
//     rowi = A + i*n
//     for j = 0 .. i-1:
//       rowj = A + j*n
//       s = rowi[j] - sum_{k<j} rowi[k]*rowj[k]
//       rowi[j] = s / rowj[j]
//     s = rowi[i] - sum_{k<i} rowi[k]^2
//     if s <= 0  then return i+1
//     rowi[i] = sqrt(s)
//   return 0

cholesky:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8               // n
    test    %r8, %r8
    jle     .Lret0                  // n <= 0 : nothing to do

    mov     %rsi, %r9               // A
    lea     0(,%r8,8), %r10         // stride in bytes = n*8

    xor     %r11, %r11              // i = 0
    mov     %r9, %r12               // rowi = A

.Louter:                            // loop over i
    xor     %rbx, %rbx              // j = 0
    mov     %r9, %r13               // rowj = A
    test    %r11, %r11
    jz      .Ldiag                  // i == 0 : no off-diagonal work

.Lcolloop:                          // loop over j = 0 .. i-1
    // ---- dot product of rowi[0..j-1] and rowj[0..j-1] ----
    vxorpd  %xmm0, %xmm0, %xmm0     // acc (vector part lives in ymm0)
    vxorpd  %xmm4, %xmm4, %xmm4     // acc2
    xor     %rcx, %rcx              // k = 0
    mov     %rbx, %rdx              // count = j

    sub     $8, %rdx
    jb      .Lj_tail4_pre           // fewer than 8 elements
.Lj_v8:
    vmovupd (%r12,%rcx,8), %ymm1
    vmovupd 32(%r12,%rcx,8), %ymm5
    vmovupd (%r13,%rcx,8), %ymm2
    vmovupd 32(%r13,%rcx,8), %ymm6
    vmulpd  %ymm2, %ymm1, %ymm1
    vmulpd  %ymm6, %ymm5, %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm4, %ymm4
    add     $8, %rcx
    sub     $8, %rdx
    jae     .Lj_v8
.Lj_tail4_pre:
    add     $8, %rdx                // remaining count (0..7)
    vaddpd  %ymm4, %ymm0, %ymm0

    cmp     $4, %rdx
    jb      .Lj_tail2
    vmovupd (%r12,%rcx,8), %ymm1
    vmovupd (%r13,%rcx,8), %ymm2
    vmulpd  %ymm2, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    sub     $4, %rdx

.Lj_tail2:
    // horizontal sum of ymm0 into xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     $2, %rdx
    jb      .Lj_tail1
    vmovupd (%r12,%rcx,8), %xmm1
    vmovupd (%r13,%rcx,8), %xmm2
    vmulpd  %xmm2, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $2, %rcx
    sub     $2, %rdx

.Lj_tail1:
    test    %rdx, %rdx
    jz      .Lj_done
    vmovsd  (%r12,%rcx,8), %xmm1
    vmovsd  (%r13,%rcx,8), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lj_done:
    // s = rowi[j] - dot
    vmovsd  (%r12,%rbx,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1
    // rowi[j] = s / rowj[j]
    vmovsd  (%r13,%rbx,8), %xmm2
    vdivsd  %xmm2, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%rbx,8)

    inc     %rbx
    add     %r10, %r13              // rowj += n
    cmp     %r11, %rbx
    jb      .Lcolloop

.Ldiag:
    // ---- s = rowi[i] - sum_{k<i} rowi[k]^2 ----
    vxorpd  %xmm0, %xmm0, %xmm0
    vxorpd  %xmm4, %xmm4, %xmm4
    xor     %rcx, %rcx
    mov     %r11, %rdx              // count = i

    sub     $8, %rdx
    jb      .Ld_tail4_pre
.Ld_v8:
    vmovupd (%r12,%rcx,8), %ymm1
    vmovupd 32(%r12,%rcx,8), %ymm5
    vmulpd  %ymm1, %ymm1, %ymm1
    vmulpd  %ymm5, %ymm5, %ymm5
    vaddpd  %ymm1, %ymm0, %ymm0
    vaddpd  %ymm5, %ymm4, %ymm4
    add     $8, %rcx
    sub     $8, %rdx
    jae     .Ld_v8
.Ld_tail4_pre:
    add     $8, %rdx
    vaddpd  %ymm4, %ymm0, %ymm0

    cmp     $4, %rdx
    jb      .Ld_tail2
    vmovupd (%r12,%rcx,8), %ymm1
    vmulpd  %ymm1, %ymm1, %ymm1
    vaddpd  %ymm1, %ymm0, %ymm0
    add     $4, %rcx
    sub     $4, %rdx

.Ld_tail2:
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm1, %xmm0, %xmm0
    vunpckhpd %xmm0, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

    cmp     $2, %rdx
    jb      .Ld_tail1
    vmovupd (%r12,%rcx,8), %xmm1
    vmulpd  %xmm1, %xmm1, %xmm1
    vunpckhpd %xmm1, %xmm1, %xmm2
    vaddsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0
    add     $2, %rcx
    sub     $2, %rdx

.Ld_tail1:
    test    %rdx, %rdx
    jz      .Ld_done
    vmovsd  (%r12,%rcx,8), %xmm1
    vmulsd  %xmm1, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Ld_done:
    vmovsd  (%r12,%r11,8), %xmm1
    vsubsd  %xmm0, %xmm1, %xmm1     // s

    // if !(s > 0) then fail (also catches NaN)
    vxorpd  %xmm2, %xmm2, %xmm2
    vcomisd %xmm2, %xmm1            // compare s with 0.0
    jbe     .Lfail                  // s <= 0  or unordered (CF or ZF set)

    vsqrtsd %xmm1, %xmm1, %xmm1
    vmovsd  %xmm1, (%r12,%r11,8)

    inc     %r11                    // i++
    add     %r10, %r12              // rowi += n
    cmp     %r8, %r11
    jb      .Louter

.Lret0:
    vzeroupper
    xor     %eax, %eax
    jmp     .Lepi

.Lfail:
    vzeroupper
    lea     1(%r11), %rax           // i + 1

.Lepi:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

    .size cholesky, .-cholesky
    .section .note.GNU-stack,"",@progbits
