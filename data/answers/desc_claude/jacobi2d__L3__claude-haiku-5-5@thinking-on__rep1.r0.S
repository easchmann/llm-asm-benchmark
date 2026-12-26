# void jacobi2d(long tsteps, long n, double *A, double *B)
# SysV AMD64: rdi=tsteps, rsi=n, rdx=A, rcx=B
# GNU as, AT&T syntax. Uses AVX (VEX-encoded) only; no AVX-512, no calls.

        .text
        .globl  jacobi2d
        .type   jacobi2d, @function

jacobi2d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r8               # r8  = half-sweep counter
        add     %r8, %r8                #     = 2*tsteps (A->B and B->A each step)
        lea     -1(%rsi), %r10          # r10 = n-1 (loop limit; interior is 1..n-2)
        mov     %rsi, %r9
        shl     $3, %r9                 # r9  = row stride in bytes (n*8)
        mov     %rdx, %r12              # r12 = source base (A)
        mov     %rcx, %r13              # r13 = destination base (B)
        vbroadcastsd .Lc02(%rip), %ymm0 # ymm0 = {0.2, 0.2, 0.2, 0.2}

.Lhalf:
        mov     $1, %r14                # i = 1
.Lrow:
        # Row pointers for row i
        mov     %r14, %rax
        imul    %r9, %rax               # rax = i*stride
        lea     (%r12,%rax), %rbx       # rbx = src row i
        lea     (%r13,%rax), %rbp       # rbp = dst row i
        mov     %rbx, %r15
        sub     %r9, %r15               # r15 = src row i-1
        lea     (%rbx,%r9), %rdi        # rdi = src row i+1

        mov     $1, %rdx                # j = 1

        # ---- AVX vector loop: 4 columns per iteration (j .. j+3), need j+4 <= n-1
.Lvec:
        lea     4(%rdx), %rax
        cmp     %r10, %rax
        ja      .Ltail

        vmovupd (%rbx,%rdx,8), %ymm1            # centre
        vaddpd  -8(%rbx,%rdx,8), %ymm1, %ymm1   # + left
        vaddpd  8(%rbx,%rdx,8), %ymm1, %ymm1    # + right
        vaddpd  (%r15,%rdx,8), %ymm1, %ymm1     # + up
        vaddpd  (%rdi,%rdx,8), %ymm1, %ymm1     # + down
        vmulpd  %ymm0, %ymm1, %ymm1             # * 0.2
        vmovupd %ymm1, (%rbp,%rdx,8)

        add     $4, %rdx
        jmp     .Lvec

        # ---- scalar tail: remaining columns j .. n-2
.Ltail:
        cmp     %r10, %rdx
        jae     .Lrownext
        vmovsd  (%rbx,%rdx,8), %xmm1
        vaddsd  -8(%rbx,%rdx,8), %xmm1, %xmm1
        vaddsd  8(%rbx,%rdx,8), %xmm1, %xmm1
        vaddsd  (%r15,%rdx,8), %xmm1, %xmm1
        vaddsd  (%rdi,%rdx,8), %xmm1, %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vmovsd  %xmm1, (%rbp,%rdx,8)
        inc     %rdx
        jmp     .Ltail

.Lrownext:
        inc     %r14
        cmp     %r10, %r14              # while i < n-1
        jb      .Lrow

        # Swap source and destination for the next half-sweep
        xchg    %r12, %r13
        dec     %r8
        jnz     .Lhalf

        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret
        .size   jacobi2d, .-jacobi2d

        .section .rodata
        .align  8
.Lc02:
        .quad   0x3FC999999999999A      # 0.2 as IEEE-754 double

        .section .note.GNU-stack,"",@progbits
