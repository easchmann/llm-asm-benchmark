    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # Save callee-saved registers that we use
    push    %rbx
    push    %r12
    push    %r13
    push    %r14

    # r12 = n
    mov     %rdi, %r12
    # r13 = L
    mov     %rsi, %r13
    # r14 = x
    mov     %rdx, %r14
    # rcx = y (already in rcx)

    # if n < 8, use scalar loop
    cmp     $8, %r12
    jl      .Lscalar

    #        n >= 8: vectorized version
    # Loop over rows i = 0 .. n-1
    xor     %r8, %r8               # i = 0 in r8
.Lrow_loop:
    # compute y[i] = sum_{j=0..i} L[i*n + j] * x[j]
    # We'll accumulate in a YMM register and then reduce at the end.

    # zero accumulation register
    vxorpd  %ymm0, %ymm0, %ymm0    # ymm0 = 0

    # j runs from 0 to i
    # We'll process 4 doubles at a time using ymm (AVX2)
    # j = 0 .. i step 4

    xor     %r9, %r9               # j = 0
    # loop body for j stepping 4
.Lj_loop:
    # Load L[i*n + j] and x[j] from memory
    # L row offset = i*n, we need i*n*8 bytes
    mov     %r8, %rax              # rax = i
    imul    %r12, %rax             # rax = i*n
    add     %r9, %rax              # rax = i*n + j
    lea     (%r13,%rax,8), %r10    # r10 = &L[i*n + j]
    lea     (%r14,%r9,8), %r11     # r11 = &x[j]

    vmovupd (%r10), %ymm1          # load 4 L elements
    vmovupd (%r11), %ymm2          # load 4 x elements
    vmulpd  %ymm2, %ymm1, %ymm1    # ymm1 = L * x (4 elements)
    vaddpd  %ymm1, %ymm0, %ymm0    # accumulate

    add     $4, %r9                # j += 4
    cmp     %r8, %r9               # compare j with i
    jle     .Lj_loop

    # If i+1 not multiple of 4, handle remainder (j == i+1, i+2, ...)
    # We already covered j=0..i in blocks of 4, but note that loop condition j<=i
    # may have overshot: if i%4 != 3, we processed extra elements? No, because
    # loop adds 4 and checks j <= i. So if i=2, we do j=0 only, and then j=4 >2 so stop.
    # We only processed j=0, but we need j=0,1,2. So we need to handle the remainder.

    # Compute j_remainder_start = (i/4)*4, and process remainder
    mov     %r8, %rax
    and     $-4, %rax              # rax = (i & ~3) = largest multiple of 4 <= i
    mov     %rax, %r9              # j = start remainder
    # Now process j = r9 .. i (at most 3 elements)
.Lremainder:
    cmp     %r8, %r9
    jg      .Ldone_row             # if j > i, done with this row
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r9, %rax
    lea     (%r13,%rax,8), %r10
    lea     (%r14,%r9,8), %r11
    vmovsd  (%r10), %xmm1
    vmovsd  (%r11), %xmm2
    vmulsd  %xmm2, %xmm1, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0    # accumulate in low double of ymm0
    inc     %r9
    jmp     .Lremainder

.Ldone_row:
    # Reduce ymm0 to a scalar and store to y[i]
    vextractf128 $1, %ymm0, %xmm1  # higher 2 doubles
    vaddpd  %xmm1, %xmm0, %xmm0    # low two + high two
    vpermilpd $1, %xmm0, %xmm1     # swap doubles
    vaddsd  %xmm1, %xmm0, %xmm0    # sum lower two
    # xmm0[0] now holds sum
    mov     %r8, %rax
    lea     (%rcx,%rax,8), %r10
    vmovsd  %xmm0, (%r10)          # store y[i]

    inc     %r8                    # i++
    cmp     %r12, %r8
    jl      .Lrow_loop

    # Restore callee-saved registers and return
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

# Scalar version for small n
.Lscalar:
    xor     %r8, %r8               # i = 0
.Lscalar_row:
    xor     %r9, %r9               # j = 0
    xorpd   %xmm0, %xmm0           # sum = 0
.Lscalar_j:
    mov     %r8, %rax
    imul    %r12, %rax
    add     %r9, %rax
    lea     (%r13,%rax,8), %r10
    lea     (%r14,%r9,8), %r11
    movsd   (%r10), %xmm1
    movsd   (%r11), %xmm2
    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0
    inc     %r9
    cmp     %r8, %r9
    jle     .Lscalar_j
    lea     (%rcx,%r8,8), %r10
    movsd   %xmm0, (%r10)
    inc     %r8
    cmp     %r12, %r8
    jl      .Lscalar_row
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size   trmv, .-trmv
