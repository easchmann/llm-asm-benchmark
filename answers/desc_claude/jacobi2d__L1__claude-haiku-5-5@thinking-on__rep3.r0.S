# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI, GNU as, AT&T syntax. AVX only (no AVX-512), no calls.

        .section .rodata
        .p2align 3
.LC_point2:
        .double 0.2

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

# Register map (inside the function):
#   rbp : pass counter (2*tsteps, alternating A->B and B->A sweeps)
#   r10 : n
#   r11 : stride in bytes (n*8)
#   r12 : src base  (swapped with r13 after every sweep)
#   r13 : dst base
#   r15 : vector limit (n-4); vector body runs while j < n-4
#   r14 : rows remaining in current sweep
#   rbx : src row i     r8: src row i+1     r9: src row i-1
#   rdx : dst row i
#   rcx : j index
#   rax : scalar limit (n-1)
#   ymm14 / xmm14 : broadcast 0.2

jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %rbp
        add     %rbp, %rbp              # passes = 2*tsteps (>= 2)
        mov     %rsi, %r10              # n
        mov     %rdx, %r12              # src = A
        mov     %rcx, %r13              # dst = B
        mov     %r10, %r11
        shl     $3, %r11                # stride = n*8 bytes
        lea     -4(%r10), %r15          # vector limit
        vbroadcastsd .LC_point2(%rip), %ymm14

.Lpass:
        lea     (%r12,%r11), %rbx       # src row i = 1
        lea     (%r13,%r11), %rdx       # dst row i = 1
        mov     %r10, %r14
        sub     $2, %r14                # n-2 interior rows

.Lrow:
        mov     %rbx, %r9
        sub     %r11, %r9               # src row i-1
        lea     (%rbx,%r11), %r8        # src row i+1

        mov     $1, %rcx                # j = 1
        cmp     %r15, %rcx
        jge     .Lscalar

.Lvec:
        vmovupd   0(%rbx,%rcx,8), %ymm0
        vaddpd    -8(%rbx,%rcx,8), %ymm0, %ymm0   # A[i][j-1]
        vaddpd    8(%rbx,%rcx,8), %ymm0, %ymm0    # A[i][j+1]
        vaddpd    0(%r8,%rcx,8), %ymm0, %ymm0     # A[i+1][j]
        vaddpd    0(%r9,%rcx,8), %ymm0, %ymm0     # A[i-1][j]
        vmulpd    %ymm14, %ymm0, %ymm0
        vmovupd   %ymm0, 0(%rdx,%rcx,8)
        add     $4, %rcx
        cmp     %r15, %rcx
        jl      .Lvec

.Lscalar:
        lea     -1(%r10), %rax          # scalar while j < n-1
.Lsc:
        cmp     %rax, %rcx
        jge     .Lsc_done
        vmovsd    0(%rbx,%rcx,8), %xmm0
        vaddsd    -8(%rbx,%rcx,8), %xmm0, %xmm0
        vaddsd    8(%rbx,%rcx,8), %xmm0, %xmm0
        vaddsd    0(%r8,%rcx,8), %xmm0, %xmm0
        vaddsd    0(%r9,%rcx,8), %xmm0, %xmm0
        vmulsd    %xmm14, %xmm0, %xmm0
        vmovsd    %xmm0, 0(%rdx,%rcx,8)
        inc     %rcx
        jmp     .Lsc
.Lsc_done:

        add     %r11, %rbx              # next src row
        add     %r11, %rdx              # next dst row
        dec     %r14
        jnz     .Lrow

        xchg    %r12, %r13              # swap src/dst for next sweep
        dec     %rbp
        jnz     .Lpass

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   jacobi2d, .-jacobi2d

        .section .note.GNU-stack,"",@progbits
