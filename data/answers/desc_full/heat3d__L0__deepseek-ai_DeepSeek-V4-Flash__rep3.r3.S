    .text
    .globl heat3d
    .type heat3d, @function

# void heat3d(long tsteps, long n, double *A, double *B)
# rdi = tsteps, rsi = n, rdx = A, rcx = B

heat3d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    push    %rbp
    sub     $8, %rsp

    mov     %rsi, %rbp          # n
    mov     %rdx, %r12          # A
    mov     %rcx, %r13          # B

    # n-2 = inner loop count (excluding boundaries)
    mov     %rbp, %rax
    sub     $2, %rax
    mov     %rax, %r14          # inner_count = n-2

    # Constants
    vbroadcastsd .LC0(%rip), %ymm13   # 0.125
    vbroadcastsd .LC1(%rip), %ymm14   # -0.25

    xor     %r15, %r15          # t = 0
.Ltloop:
    cmp     %rdi, %r15
    jge     .Ldone_t

    # ============ First loop: B = f(A) ============
    mov     $1, %rbx            # i
.Liloop1:
    cmp     %rbp, %rbx
    jge     .Liloop1_end

    mov     $1, %r9             # j
.Ljloop1:
    cmp     %rbp, %r9
    jge     .Ljloop1_end

    # i*n = rdx
    mov     %rbx, %rdx
    imul    %rbp, %rdx          # i*n

    # (i*n + j)*n = rax   (base offset for this (i,j) row)
    lea     (%rdx,%r9), %rax    # i*n + j
    imul    %rbp, %rax          # (i*n + j)*n

    lea     (%r12,%rax,8), %rsi   # A[i,j,0]
    lea     (%r13,%rax,8), %rdi   # B[i,j,0]

    # precompute offsets for i+1 and i-1 planes
    lea     (%rdx,%rbp), %r10   # (i+1)*n
    lea     (%r12,%r10,8), %r8  # A[i+1,0,0] actually we need at (i+1,j,k) later
    lea     (%rdx), %r11
    sub     %rbp, %r11          # (i-1)*n

    # k loop: 1 .. n-2 (inclusive) => count = n-2
    mov     $1, %r10            # k
    mov     %r14, %rcx          # count
    xor     %r8, %r8            # used later

.Lkloop1:
    # load A[i-1,j,k], A[i+1,j,k] via computed offsets
    # Use simple scalar loads for correctness — we'll vectorize the j-loop later if needed.
    # For now, do scalar version but with better register usage and no recalculations.

    # A[i-1,j,k]
    mov     %r11, %rdx
    add     %r9, %rdx
    imul    %rbp, %rdx
    add     %r10, %rdx
    movsd   (%r12,%rdx,8), %xmm0    # A[i-1,j,k]

    # A[i+1,j,k]
    mov     %rdx, %r8
    add     %rbp, %r8               # (i-1+2)*n = (i+1)*n
    movsd   (%r12,%r8,8), %xmm1    # A[i+1,j,k]

    # A[i,j,k]
    movsd   (%rsi,%r10,8), %xmm2

    # A[i,j+1,k]
    lea     (%rsi,%r10,8), %rax
    movsd   (%rax,%rbp,8), %xmm3   # A[i,j+1,k] (next j row)

    # A[i,j-1,k]
    mov     %rbp, %rcx
    neg     %rcx
    movsd   (%rax,%rcx,8), %xmm4  # A[i,j-1,k]

    # A[i,j,k+1]
    movsd   8(%rsi,%r10,8), %xmm5

    # A[i,j,k-1]
    movsd   -8(%rsi,%r10,8), %xmm6

    # compute: sum = A[i+1]+A[i-1]+A[i,j+1]+A[i,j-1]+A[i,j,k+1]+A[i,j,k-1]-6*A[i]
    movsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7

    # 6*A[i]
    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8

    subsd   %xmm8, %xmm7
    mulsd   .LC0(%rip), %xmm7
    addsd   %xmm2, %xmm7

    movsd   %xmm7, (%rdi,%r10,8)

    inc     %r10
    cmp     %rbp, %r10
    jl      .Lkloop1

    inc     %r9
    jmp     .Ljloop1
.Ljloop1_end:
    inc     %rbx
    jmp     .Liloop1
.Liloop1_end:

    # ============ Second loop: A = f(B) ============
    mov     $1, %rbx
.Liloop2:
    cmp     %rbp, %rbx
    jge     .Liloop2_end

    mov     $1, %r9
.Ljloop2:
    cmp     %rbp, %r9
    jge     .Ljloop2_end

    mov     %rbx, %rdx
    imul    %rbp, %rdx
    lea     (%rdx,%r9), %rax
    imul    %rbp, %rax

    lea     (%r13,%rax,8), %rsi   # B[i,j,0]
    lea     (%r12,%rax,8), %rdi   # A[i,j,0]

    mov     %rdx, %r11
    sub     %rbp, %r11            # (i-1)*n

    mov     $1, %r10
.Lkloop2:
    # B[i-1,j,k]
    mov     %r11, %rdx
    add     %r9, %rdx
    imul    %rbp, %rdx
    add     %r10, %rdx
    movsd   (%r13,%rdx,8), %xmm0

    # B[i+1,j,k]
    mov     %rdx, %r8
    add     %rbp, %r8
    movsd   (%r13,%r8,8), %xmm1

    # B[i,j,k]
    movsd   (%rsi,%r10,8), %xmm2

    # B[i,j+1,k]
    lea     (%rsi,%r10,8), %rax
    movsd   (%rax,%rbp,8), %xmm3

    # B[i,j-1,k]
    mov     %rbp, %rcx
    neg     %rcx
    movsd   (%rax,%rcx,8), %xmm4

    # B[i,j,k+1]
    movsd   8(%rsi,%r10,8), %xmm5

    # B[i,j,k-1]
    movsd   -8(%rsi,%r10,8), %xmm6

    movsd   %xmm0, %xmm7
    addsd   %xmm1, %xmm7
    addsd   %xmm3, %xmm7
    addsd   %xmm4, %xmm7
    addsd   %xmm5, %xmm7
    addsd   %xmm6, %xmm7

    movsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8
    addsd   %xmm2, %xmm8

    subsd   %xmm8, %xmm7
    mulsd   .LC0(%rip), %xmm7
    addsd   %xmm2, %xmm7

    movsd   %xmm7, (%rdi,%r10,8)

    inc     %r10
    cmp     %rbp, %r10
    jl      .Lkloop2

    inc     %r9
    jmp     .Ljloop2
.Ljloop2_end:
    inc     %rbx
    jmp     .Liloop2
.Liloop2_end:

    inc     %r15
    jmp     .Ltloop

.Ldone_t:
    add     $8, %rsp
    pop     %rbp
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

    .section .rodata
.LC0:   .double 0.125
.LC1:   .double -0.25
