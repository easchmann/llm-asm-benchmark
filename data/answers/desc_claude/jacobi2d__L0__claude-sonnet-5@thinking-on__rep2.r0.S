.section .rodata
.align 8
.Lconst02:
    .double 0.2

.text
.globl jacobi2d
.type jacobi2d, @function

# Computes dst[i][j] = 0.2 * (src[i][j] + src[i][j-1] + src[i][j+1]
#                              + src[i+1][j] + src[i-1][j])
# for interior rows/cols, using:
#   r9  = n*8            (row stride in bytes)
#   r10 = (n-2)*8         (byte span of inner columns)
#   r11 = (n-2)*n*8       (byte span of inner rows)
.macro SWEEP src, dst
    lea     (\src,%r9,1), %rax     # rax = row 1 start of src
    lea     (\dst,%r9,1), %rcx     # rcx = row 1 start of dst
    lea     (%rax,%r11,1), %r14    # r14 = row loop end address
.Lrowloop\@:
    lea     8(%rax), %rbx          # pSrcCol  = &src[i][1]
    lea     8(%rax), %rdx
    sub     %r9, %rdx              # pPrevCol = &src[i-1][1]
    lea     8(%rax,%r9,1), %rsi    # pNextCol = &src[i+1][1]
    lea     8(%rcx), %rdi          # pDstCol  = &dst[i][1]
    lea     (%rbx,%r10,1), %r8     # column loop end address
.Lcolloop\@:
    movsd   (%rbx), %xmm0
    movsd   -8(%rbx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   8(%rbx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rdx), %xmm1
    addsd   %xmm1, %xmm0
    movsd   (%rsi), %xmm1
    addsd   %xmm1, %xmm0
    mulsd   %xmm15, %xmm0
    movsd   %xmm0, (%rdi)

    add     $8, %rbx
    add     $8, %rdx
    add     $8, %rsi
    add     $8, %rdi
    cmp     %r8, %rbx
    jne     .Lcolloop\@

    add     %r9, %rax
    add     %r9, %rcx
    cmp     %r14, %rax
    jne     .Lrowloop\@
.endm

jacobi2d:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r15          # tsteps
    mov     %rdx, %r12          # A
    mov     %rcx, %r13          # B

    lea     (,%rsi,8), %r9      # r9 = n*8  (row stride in bytes)

    mov     %rsi, %rax
    sub     $2, %rax            # rax = n-2
    mov     %rax, %r10
    shl     $3, %r10            # r10 = (n-2)*8
    mov     %rax, %r11
    imul    %r9, %r11           # r11 = (n-2)*n*8

    movsd   .Lconst02(%rip), %xmm15

    test    %r15, %r15
    jle     .Lend

.Ltloop:
    SWEEP   %r12, %r13          # B = f(A)
    SWEEP   %r13, %r12          # A = f(B)
    dec     %r15
    jnz     .Ltloop

.Lend:
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret
.size jacobi2d, .-jacobi2d
