    .text
    .globl jacobi2d
    .type jacobi2d, @function

# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
#
# Register allocation inside the stencil sweeps:
#   r8  = n
#   r9  = rowbytes = n*8
#   r10 = ninner   = n-2      (interior columns per row)
#   r11 = i limit  = n-1
#   rbx = tsteps counter
#   r12 = i (current row)
#   r13 = src row base pointer &src[i*n]
#   r14 = dst row base pointer &dst[i*n]
#   rax = moving src pointer (points at column j-1)
#   rdi = moving dst pointer (points at column j-1)
#   rsi = remaining interior columns in this row
#   ymm14 / xmm15 = 0.2

# STENCIL src, dst : one full sweep dst[i][j] = 0.2*(5-point of src)
.macro STENCIL src, dst
    mov     $1, %r12                    # i = 1
.Lrow\@:
    cmp     %r11, %r12                  # i < n-1 ?
    jge     .Lrowdone\@

    mov     %r12, %rax
    imul    %r9, %rax                   # i * rowbytes
    lea     (\src,%rax), %r13           # &src[i*n]
    lea     (\dst,%rax), %r14           # &dst[i*n]

    mov     %r13, %rax                  # src cursor at column 0
    mov     %r14, %rdi                  # dst cursor at column 0
    mov     %r10, %rsi                  # remaining = n-2

    # ---- 4-wide AVX body: columns j, j+1, j+2, j+3 ----
    cmp     $4, %rsi
    jl      .Ltail\@
.Lvec\@:
    vmovupd 8(%rax), %ymm0              # center  src[i][j]
    vaddpd  (%rax), %ymm0, %ymm0        # west    src[i][j-1]
    vaddpd  16(%rax), %ymm0, %ymm0      # east    src[i][j+1]
    mov     %rax, %rcx
    sub     %r9, %rcx
    vaddpd  8(%rcx), %ymm0, %ymm0       # north   src[i-1][j]
    mov     %rax, %rcx
    add     %r9, %rcx
    vaddpd  8(%rcx), %ymm0, %ymm0       # south   src[i+1][j]
    vmulpd  %ymm14, %ymm0, %ymm0
    vmovupd %ymm0, 8(%rdi)
    add     $32, %rax
    add     $32, %rdi
    sub     $4, %rsi
    cmp     $4, %rsi
    jge     .Lvec\@

    # ---- scalar tail: 0..3 remaining columns ----
.Ltail\@:
    test    %rsi, %rsi
    jle     .Lnextrow\@
.Lscal\@:
    vmovsd  8(%rax), %xmm0
    vaddsd  (%rax), %xmm0, %xmm0
    vaddsd  16(%rax), %xmm0, %xmm0
    mov     %rax, %rcx
    sub     %r9, %rcx
    vaddsd  8(%rcx), %xmm0, %xmm0
    mov     %rax, %rcx
    add     %r9, %rcx
    vaddsd  8(%rcx), %xmm0, %xmm0
    vmulsd  %xmm15, %xmm0, %xmm0
    vmovsd  %xmm0, 8(%rdi)
    add     $8, %rax
    add     $8, %rdi
    dec     %rsi
    jnz     .Lscal\@

.Lnextrow\@:
    inc     %r12
    jmp     .Lrow\@
.Lrowdone\@:
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    test    %rdi, %rdi                  # tsteps <= 0 -> nothing
    jle     .Lexit
    cmp     $3, %rsi                    # n < 3 -> no interior
    jl      .Lexit

    mov     %rdi, %rbx                  # tsteps counter
    mov     %rsi, %r8                   # n
    mov     %rdx, %r15                  # A
    mov     %rcx, %rdx                  # B  (free rcx for scratch)

    lea     0(,%r8,8), %r9              # rowbytes = n*8
    mov     %r8, %r10
    sub     $2, %r10                    # ninner = n-2
    mov     %r8, %r11
    sub     $1, %r11                    # ilimit = n-1

    vbroadcastsd .Lc02(%rip), %ymm14
    vmovsd  .Lc02(%rip), %xmm15

.Ltime:
    STENCIL %r15, %rdx                  # B = 0.2 * stencil(A)
    STENCIL %rdx, %r15                  # A = 0.2 * stencil(B)
    dec     %rbx
    jnz     .Ltime

    vzeroupper
.Lexit:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
    .size jacobi2d, .-jacobi2d

    .section .rodata
    .align 8
.Lc02:
    .double 0.2

    .section .note.GNU-stack,"",@progbits
