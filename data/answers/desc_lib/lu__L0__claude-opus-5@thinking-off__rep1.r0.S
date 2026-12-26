    .text
    .globl  lu
    .type   lu, @function

// long lu(long n, double *A, long *ipiv)
//   rdi = n, rsi = A, rdx = ipiv
//
// Persistent registers:
//   r8  = n
//   r9  = A base pointer
//   r10 = ipiv
//   r11 = rowbytes = 8*n
//   r12 = k
//   r13 = info
//   rbx = &A[k*n + k]
//   xmm7 = absolute-value mask

lu:
    push    %rbp
    mov     %rsp, %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8                   // n
    mov     %rsi, %r9                   // A
    mov     %rdx, %r10                  // ipiv
    xor     %r13, %r13                  // info = 0

    test    %r8, %r8
    jle     .Lret

    lea     0(,%r8,8), %r11             // rowbytes = 8*n

    mov     $0x7fffffffffffffff, %rax
    movq    %rax, %xmm7
    movddup %xmm7, %xmm7                // abs mask in both lanes

    xor     %r12, %r12                  // k = 0
    mov     %r9, %rbx                   // &A[0*n + 0]

//=====================================================================
// main k loop
//=====================================================================
.Lkloop:
//---------------------------------------------------------------------
// Partial pivot search over rows k..n-1 in column k.
//   rcx = p, rax = i, rdi = &A[i*n+k], xmm0 = |A[p*n+k]|
//---------------------------------------------------------------------
    mov     %r12, %rcx                  // p = k
    movsd   (%rbx), %xmm0
    andpd   %xmm7, %xmm0                // best = |A[k*n+k]|
    lea     1(%r12), %rax               // i = k+1
    cmp     %r8, %rax
    jge     .Lpivdone
    lea     (%rbx,%r11), %rdi           // &A[(k+1)*n+k]
.Lpivloop:
    movsd   (%rdi), %xmm1
    andpd   %xmm7, %xmm1
    comisd  %xmm0, %xmm1                // |A[i*n+k]| > best ?
    jbe     .Lpivnext
    movapd  %xmm1, %xmm0
    mov     %rax, %rcx                  // p = i
.Lpivnext:
    add     %r11, %rdi
    inc     %rax
    cmp     %r8, %rax
    jl      .Lpivloop
.Lpivdone:
    mov     %rcx, (%r10,%r12,8)         // ipiv[k] = p

//---------------------------------------------------------------------
// rdi = &A[k*n + 0], rsi = &A[p*n + 0]
//---------------------------------------------------------------------
    mov     %r12, %rax
    imul    %r11, %rax
    lea     (%r9,%rax), %rdi            // row k base
    mov     %rcx, %rax
    imul    %r11, %rax
    lea     (%r9,%rax), %rsi            // row p base

    // if (A[p*n+k] != 0.0)   -- NaN is treated as nonzero
    movsd   (%rsi,%r12,8), %xmm2
    xorpd   %xmm3, %xmm3
    ucomisd %xmm3, %xmm2
    jp      .Lnonzero
    jne     .Lnonzero

    // ---- exactly zero pivot: record first singular column ----
    test    %r13, %r13
    jnz     .Lupdate
    lea     1(%r12), %r13               // info = k+1
    jmp     .Lupdate

.Lnonzero:
    cmp     %r12, %rcx
    je      .Lnoswap

//---------------------------------------------------------------------
// Swap complete rows k and p (n elements each).
//---------------------------------------------------------------------
    xor     %rax, %rax
    mov     %r8, %rdx
    and     $-4, %rdx                   // n rounded down to multiple of 4
    jz      .Lswtail
.Lsw4:
    vmovupd (%rdi,%rax,8), %ymm0
    vmovupd (%rsi,%rax,8), %ymm1
    vmovupd %ymm1, (%rdi,%rax,8)
    vmovupd %ymm0, (%rsi,%rax,8)
    add     $4, %rax
    cmp     %rdx, %rax
    jl      .Lsw4
.Lswtail:
    cmp     %r8, %rax
    jge     .Lnoswap
.Lsw1:
    movsd   (%rdi,%rax,8), %xmm0
    movsd   (%rsi,%rax,8), %xmm1
    movsd   %xmm1, (%rdi,%rax,8)
    movsd   %xmm0, (%rsi,%rax,8)
    inc     %rax
    cmp     %r8, %rax
    jl      .Lsw1

.Lnoswap:
//---------------------------------------------------------------------
// Scale the subdiagonal column: A[i*n+k] /= A[k*n+k], i = k+1..n-1
//---------------------------------------------------------------------
    movsd   (%rbx), %xmm2               // A[k*n+k] after the swap
    lea     1(%r12), %rax               // i = k+1
    cmp     %r8, %rax
    jge     .Lupdate
    lea     (%rbx,%r11), %rdi           // &A[(k+1)*n+k]
.Lscale:
    movsd   (%rdi), %xmm0
    divsd   %xmm2, %xmm0
    movsd   %xmm0, (%rdi)
    add     %r11, %rdi
    inc     %rax
    cmp     %r8, %rax
    jl      .Lscale

.Lupdate:
//---------------------------------------------------------------------
// Rank-1 update of the trailing m x m submatrix, m = n-1-k:
//   for i in (k,n): for j in (k,n): A[i*n+j] -= A[i*n+k]*A[k*n+j]
//
//   rcx = m, rdx = rows remaining
//   r15 = &A[k*n+k+1] (pivot row segment)
//   r14 = &A[i*n+k],  rdi = &A[i*n+k+1]
//---------------------------------------------------------------------
    mov     %r8, %rcx
    sub     %r12, %rcx
    dec     %rcx                        // m = n-1-k
    jle     .Lknext

    lea     8(%rbx), %r15               // &A[k*n+k+1]
    lea     (%rbx,%r11), %r14           // &A[(k+1)*n+k]
    mov     %rcx, %rdx                  // m rows to update

.Lirow:
    vbroadcastsd (%r14), %ymm1          // l = A[i*n+k]
    lea     8(%r14), %rdi               // &A[i*n+k+1]
    xor     %rax, %rax                  // j index within segment
    mov     %rcx, %rsi
    and     $-4, %rsi                   // m rounded down to multiple of 4
    jz      .Ljtail
.Lj4:
    vmovupd (%r15,%rax,8), %ymm2        // A[k*n+k+1+j ..]
    vmovupd (%rdi,%rax,8), %ymm3        // A[i*n+k+1+j ..]
    vmulpd  %ymm1, %ymm2, %ymm2
    vsubpd  %ymm2, %ymm3, %ymm3
    vmovupd %ymm3, (%rdi,%rax,8)
    add     $4, %rax
    cmp     %rsi, %rax
    jl      .Lj4
.Ljtail:
    cmp     %rcx, %rax
    jge     .Ljdone
.Lj1:
    vmovsd  (%r15,%rax,8), %xmm2
    vmulsd  %xmm1, %xmm2, %xmm2
    vmovsd  (%rdi,%rax,8), %xmm3
    vsubsd  %xmm2, %xmm3, %xmm3
    vmovsd  %xmm3, (%rdi,%rax,8)
    inc     %rax
    cmp     %rcx, %rax
    jl      .Lj1
.Ljdone:
    add     %r11, %r14
    dec     %rdx
    jnz     .Lirow

.Lknext:
    add     %r11, %rbx
    add     $8, %rbx                    // &A[(k+1)*n + (k+1)]
    inc     %r12
    cmp     %r8, %r12
    jl      .Lkloop

.Lret:
    vzeroupper
    mov     %r13, %rax                  // return info
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size   lu, .-lu
