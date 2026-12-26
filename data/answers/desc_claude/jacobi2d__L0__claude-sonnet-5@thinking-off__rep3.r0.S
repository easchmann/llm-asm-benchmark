# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Computes, for tsteps iterations, alternating 5-point stencil averaging
# between A->B and B->A on the interior of the n x n matrices.

    .text
    .globl jacobi2d
    .type jacobi2d, @function

jacobi2d:
    push    %rbx
    push    %rbp
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    cmp     $3, %rsi
    jl      .Ldone
    test    %rdi, %rdi
    jle     .Ldone

    mov     %rdi, %r8        # r8  = tsteps counter
    mov     %rsi, %r9        # r9  = n
    mov     %rdx, %r10       # r10 = A pointer
    mov     %rcx, %r11       # r11 = B pointer

.Ltime_loop:
    mov     %r10, %rdx       # src = A
    mov     %r11, %rcx       # dst = B
    call    .Lsweep

    mov     %r11, %rdx       # src = B
    mov     %r10, %rcx       # dst = A
    call    .Lsweep

    dec     %r8
    jnz     .Ltime_loop

.Ldone:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbp
    pop     %rbx
    ret

# -------------------------------------------------------------------
# .Lsweep: src=%rdx, dst=%rcx, n=%r9 (n, and r8/r10/r11 preserved)
# dst[i*n+j] = 0.2*(src[i*n+j]+src[i*n+j-1]+src[i*n+j+1]
#                    +src[(i+1)*n+j]+src[(i-1)*n+j])
# for i,j in [1, n-2]
# -------------------------------------------------------------------
.Lsweep:
    mov     %r9, %r13
    sub     $2, %r13            # r13 = n-2 (max valid i and j)
    cmp     $1, %r13
    jl      .Lsweep_ret          # no interior if n-2 < 1

    mov     $1, %r14             # r14 = i

.Lrow_loop:
    cmp     %r13, %r14
    jg      .Lsweep_ret

    # compute row element offsets relative to i
    mov     %r14, %rax
    imul    %r9, %rax            # rax = i*n
    mov     %rax, %rbx
    sub     %r9, %rbx            # rbx = (i-1)*n
    mov     %rax, %rbp
    add     %r9, %rbp            # rbp = (i+1)*n

    lea     (%rdx,%rax,8), %rax  # rax = &src[i*n]      cur
    lea     (%rdx,%rbx,8), %rbx  # rbx = &src[(i-1)*n]  up
    lea     (%rdx,%rbp,8), %rbp  # rbp = &src[(i+1)*n]  down
    # dst row pointer
    mov     %r14, %rsi
    imul    %r9, %rsi
    lea     (%rcx,%rsi,8), %r15  # r15 = &dst[i*n]

    mov     $1, %r12             # r12 = j

.Lcol_loop:
    cmp     %r13, %r12
    jg      .Lrow_next

    mov     %r12, %rsi
    shl     $3, %rsi             # rsi = j*8 (byte offset of column j)

    movsd   (%rax,%rsi), %xmm0        # center: src[i*n+j]
    movsd   -8(%rax,%rsi), %xmm1      # left:   src[i*n+j-1]
    addsd   %xmm1, %xmm0
    movsd   8(%rax,%rsi), %xmm1       # right:  src[i*n+j+1]
    addsd   %xmm1, %xmm0
    movsd   (%rbp,%rsi), %xmm1        # down:   src[(i+1)*n+j]
    addsd   %xmm1, %xmm0
    movsd   (%rbx,%rsi), %xmm1        # up:     src[(i-1)*n+j]
    addsd   %xmm1, %xmm0
    mulsd   .Lconst(%rip), %xmm0
    movsd   %xmm0, (%r15,%rsi)        # dst[i*n+j]

    inc     %r12
    jmp     .Lcol_loop

.Lrow_next:
    inc     %r14
    jmp     .Lrow_loop

.Lsweep_ret:
    ret

    .section .rodata
    .align 8
.Lconst:
    .double 0.2
