    .text
    .globl  trmv
    .type   trmv, @function

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r8          # n
    mov     %rsi, %r9          # L
    mov     %rdx, %r10         # x
    mov     %rcx, %r11         # y

    # Handle n=1 scalar case
    cmp     $1, %r8
    jne     .Lgeneral

    movsd   (%r9), %xmm0
    mulsd   (%r10), %xmm0
    movsd   %xmm0, (%r11)
    jmp     .Ldone

.Lgeneral:
    xor     %r12, %r12         # i = 0

.Louter_loop:
    # Compute row start: L + i*n*8
    mov     %r12, %rax
    imul    %r8, %rax
    shl     $3, %rax
    lea     (%r9,%rax), %r14   # r14 = &L[i][0]

    vxorpd  %xmm0, %xmm0, %xmm0  # sum = 0

    # j goes from 0 to i inclusive -> i+1 elements
    mov     %r12, %rbx         # rbx = i
    inc     %rbx               # rbx = i+1 (upper bound exclusive)

    # Vector loop: process 4 at a time, but only up to i+1
    mov     %rbx, %rax
    and     $-4, %rax          # rax = (i+1) rounded down to multiple of 4
    xor     %r13, %r13         # j = 0

    cmp     %rax, %r13
    jge     .Lscalar_part

.Lvector_loop:
    # Load 4 L values: L[i][j..j+3]
    mov     %r13, %rdx
    shl     $3, %rdx
    vmovupd (%r14,%rdx), %ymm1

    # Load 4 x values: x[j..j+3]
    vmovupd (%r10,%rdx), %ymm2

    vmulpd  %ymm2, %ymm1, %ymm3
    vaddpd  %ymm3, %ymm0, %ymm0

    add     $4, %r13
    cmp     %rax, %r13
    jl      .Lvector_loop

    # Reduce ymm0 (4 doubles) to scalar in xmm0
    vextractf128 $1, %ymm0, %xmm1
    vaddpd  %xmm0, %xmm1, %xmm0
    vshufpd $0x1, %xmm0, %xmm0, %xmm1   # swap low/high 64-bit
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_part:
    # Process remaining elements: j from r13 to i (inclusive)
    cmp     %r13, %rbx
    jle     .Lstore_result

.Lscalar_loop:
    # Load L[i][j]
    mov     %r13, %rdx
    shl     $3, %rdx
    movsd   (%r14,%rdx), %xmm1

    # Load x[j]
    movsd   (%r10,%rdx), %xmm2

    mulsd   %xmm2, %xmm1
    addsd   %xmm1, %xmm0

    inc     %r13
    cmp     %r13, %rbx
    jg      .Lscalar_loop

.Lstore_result:
    # Store sum to y[i]
    mov     %r12, %rdx
    shl     $3, %rdx
    movsd   %xmm0, (%r11,%rdx)

    inc     %r12
    cmp     %r12, %r8
    jg      .Louter_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret

    .size   trmv, .-trmv
