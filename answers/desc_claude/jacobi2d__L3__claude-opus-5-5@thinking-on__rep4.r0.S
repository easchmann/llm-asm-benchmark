# void jacobi2d(long tsteps, long n, double *A, double *B)
#   rdi = tsteps, rsi = n, rdx = A, rcx = B
# Each element is computed as (((c + left) + right) + down) + up, then * 0.2.

        .section .rodata
        .align 8
.Lc02:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

# One sweep: dst[i][j] = 0.2*(src[i][j]+src[i][j-1]+src[i][j+1]+src[i+1][j]+src[i-1][j])
#   r8  = row stride in bytes (n*8)
#   r9  = -row stride
#   rsi = m = n-2 (interior count per dimension)
#   ymm15 = broadcast 0.2
.macro SWEEP src, dst
        lea     (\src,%r8), %r10        # src row 1
        lea     (\dst,%r8), %r11        # dst row 1
        mov     %rsi, %rax              # row counter
1:
        lea     8(%r10), %rbx           # &src[i][1]
        lea     8(%r11), %r12           # &dst[i][1]
        mov     %rsi, %r13              # column counter
        cmp     $4, %r13
        jb      3f
2:
        vmovupd (%rbx), %ymm0
        vaddpd  -8(%rbx), %ymm0, %ymm0
        vaddpd  8(%rbx), %ymm0, %ymm0
        vaddpd  (%rbx,%r8), %ymm0, %ymm0
        vaddpd  (%rbx,%r9), %ymm0, %ymm0
        vmulpd  %ymm15, %ymm0, %ymm0
        vmovupd %ymm0, (%r12)
        add     $32, %rbx
        add     $32, %r12
        sub     $4, %r13
        cmp     $4, %r13
        jae     2b
3:
        test    %r13, %r13
        jz      5f
4:
        vmovsd  (%rbx), %xmm0
        vaddsd  -8(%rbx), %xmm0, %xmm0
        vaddsd  8(%rbx), %xmm0, %xmm0
        vaddsd  (%rbx,%r8), %xmm0, %xmm0
        vaddsd  (%rbx,%r9), %xmm0, %xmm0
        vmulsd  %xmm15, %xmm0, %xmm0
        vmovsd  %xmm0, (%r12)
        add     $8, %rbx
        add     $8, %r12
        dec     %r13
        jnz     4b
5:
        add     %r8, %r10
        add     %r8, %r11
        dec     %rax
        jnz     1b
.endm

jacobi2d:
        push    %rbx
        push    %r12
        push    %r13

        lea     0(,%rsi,8), %r8         # stride bytes
        mov     %r8, %r9
        neg     %r9                     # -stride
        sub     $2, %rsi                # m = n-2
        vbroadcastsd .Lc02(%rip), %ymm15

        test    %rdi, %rdi
        jle     .Ldone
        test    %rsi, %rsi
        jle     .Ldone

.Ltloop:
        SWEEP   %rdx, %rcx              # A -> B
        SWEEP   %rcx, %rdx              # B -> A
        dec     %rdi
        jnz     .Ltloop

.Ldone:
        vzeroupper
        pop     %r13
        pop     %r12
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d
        .section .note.GNU-stack,"",@progbits
