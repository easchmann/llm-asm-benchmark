# void trmm(long m, long n, double alpha, const double *A, double *B)
# Unit lower triangular solve: B = alpha * (unit-L^{-1} applied to B), row-major.
# AT&T syntax, System V AMD64, AVX (256-bit), no AVX-512, no calls.

    .text
    .globl  trmm
    .type   trmm, @function
trmm:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    # --- setup -------------------------------------------------------------
    mov     %rsi, %rbx
    shl     $3, %rbx            # rbx = sB = n*8   (B row stride, bytes)
    mov     %rdi, %r11
    shl     $3, %r11            # r11 = sA = m*8   (A column stride, bytes)
    mov     %rdx, %r8           # r8  = A base
    mov     %rcx, %rbp          # rbp = B base
    mov     %rcx, %r12          # r12 = current column-block pointer
    mov     %rsi, %rax
    and     $-4, %rax           # n & ~3 (full column blocks)
    shl     $3, %rax
    add     %rcx, %rax
    mov     %rax, %r10          # r10 = B + (n & ~3)*8 : end of full blocks
    mov     %rsi, %r9
    and     $3, %r9             # r9  = tail column count (n & 3)
    vbroadcastsd %xmm0, %ymm15   # ymm15 = alpha broadcast

    # --- main pass: full 4-wide column blocks ------------------------------
.Lfull_blocks:
    xor     %ecx, %ecx          # i = 0
    mov     %r12, %rax          # rax = &B[i][jb]
    lea     (%r8,%r11), %r13    # r13 = &A[(i+1)*m + i] for i=0
.Lfull_i:
    vmovupd (%rax), %ymm2       # acc = B[i][jb..jb+3]
    mov     %r13, %rdx          # rdx -> A[k][i], k = i+1
    lea     (%rax,%rbx), %r14   # r14 -> B[k][jb..jb+3], k = i+1
    mov     %rdi, %r15
    sub     %rcx, %r15
    dec     %r15                # r15 = m-1-i  (inner trip count)
.Lfull_k:
    vbroadcastsd (%rdx), %ymm4  # ymm4 = A[k][i]
    vmovupd (%r14), %ymm1       # ymm1 = B[k][jb..jb+3]
    vmulpd  %ymm4, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     %r11, %rdx          # k++
    add     %rbx, %r14
    dec     %r15
    jne     .Lfull_k
    vmulpd  %ymm15, %ymm2, %ymm2    # scale by alpha
    vmovupd %ymm2, (%rax)
    add     %rbx, %rax          # next row of B within this block
    add     %r11, %r13
    add     $8, %r13            # advance A column anchor for next i
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Lfull_i
    add     $32, %r12           # next column block
    cmp     %r10, %r12
    jb      .Lfull_blocks

    # --- tail pass: n & 3 remaining columns, masked ------------------------
    test    %r9, %r9
    jz      .Ldone

    cmp     $1, %r9
    je      .Lmask1
    cmp     $2, %r9
    je      .Lmask2
    vmovdqa MASK3(%rip), %ymm5
    jmp     .Lmask_done
.Lmask1:
    vmovdqa MASK1(%rip), %ymm5
    jmp     .Lmask_done
.Lmask2:
    vmovdqa MASK2(%rip), %ymm5
.Lmask_done:
    xor     %ecx, %ecx          # i = 0
    mov     %r12, %rax          # rax -> first tail column (== r10)
    lea     (%r8,%r11), %r13
.Ltail_i:
    vmaskmovpd %ymm5, (%rax), %ymm2   # masked load of B[i][jb..]
    mov     %r13, %rdx
    lea     (%rax,%rbx), %r14
    mov     %rdi, %r15
    sub     %rcx, %r15
    dec     %r15
.Ltail_k:
    vbroadcastsd (%rdx), %ymm4    # A[k][i]
    vmaskmovpd %ymm5, (%r14), %ymm1   # masked load B[k][jb..]
    vmulpd  %ymm4, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm2, %ymm2
    add     %r11, %rdx
    add     %rbx, %r14
    dec     %r15
    jne     .Ltail_k
    vmulpd  %ymm15, %ymm2, %ymm2
    vmaskmovpd %ymm2, %ymm5, (%rax)   # masked store
    add     %rbx, %rax
    add     %r11, %r13
    add     $8, %r13
    inc     %rcx
    cmp     %rdi, %rcx
    jb      .Ltail_i

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret
    .size   trmm, .-trmm

    .section .rodata
    .align  32
MASK1:  .quad -1, 0, 0, 0
MASK2:  .quad -1, -1, 0, 0
MASK3:  .quad -1, -1, -1, 0
