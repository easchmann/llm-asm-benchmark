# void heat3d(long tsteps, long n, double *A, double *B)
# System V AMD64, GNU as, AT&T syntax. Uses AVX (ymm) with a scalar tail.
#
# Each sweep reads src and writes dst, so the 2*tsteps sweeps alternate
# A->B, B->A, ... starting with A->B. Boundaries are never written.
#
# Register map:
#   r8  = src base        r9  = dst base
#   r10 = n-2 (interior)  r11 = row stride bytes  (n*8)
#   r12 = plane stride    r13 = -plane stride
#   r14 = -row stride     r15 = sweeps remaining
#   rbx = i, rcx = j, rsi/rdi = src/dst ptr at (i,j,1), rdx = k count

        .text
        .globl  heat3d
        .type   heat3d, @function

heat3d:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdx, %r8                 # src = A
        mov     %rcx, %r9                 # dst = B
        lea     (%rdi,%rdi), %r15         # sweeps = 2*tsteps
        lea     -2(%rsi), %r10            # K = n-2
        mov     %rsi, %r11
        shl     $3, %r11                  # row stride = n*8
        mov     %r11, %r12
        imul    %rsi, %r12                # plane stride = n*n*8
        mov     %r12, %r13
        neg     %r13
        mov     %r11, %r14
        neg     %r14

        vbroadcastsd .LC_0125(%rip), %ymm14   # 0.125 in all lanes

.Lsweep:
        test    %r15, %r15
        jz      .Ldone

        mov     $1, %rbx                  # i = 1
.Li_loop:
        cmp     %r10, %rbx
        jg      .Li_done

        mov     $1, %rcx                  # j = 1
.Lj_loop:
        cmp     %r10, %rcx
        jg      .Lj_done

        # rbp = i*plane + j*row + 8  (element (i,j,1))
        mov     %rbx, %rbp
        imul    %r12, %rbp
        mov     %rcx, %rax
        imul    %r11, %rax
        add     %rax, %rbp
        add     $8, %rbp
        lea     (%r8,%rbp), %rsi
        lea     (%r9,%rbp), %rdi
        mov     %r10, %rdx               # k count

        # ---- vector loop: 4 doubles per iteration ----
.Lk_vec:
        cmp     $4, %rdx
        jl      .Lk_tail

        vmovupd (%rsi), %ymm0            # c
        vaddpd  %ymm0, %ymm0, %ymm1      # c2 = 2.0*c

        vmovupd (%rsi,%r12), %ymm2       # A(i+1)
        vsubpd  %ymm1, %ymm2, %ymm2      # A(i+1) - 2c
        vaddpd  (%rsi,%r13), %ymm2, %ymm2  # + A(i-1)
        vmulpd  %ymm14, %ymm2, %ymm2     # t1

        vmovupd (%rsi,%r11), %ymm3       # A(j+1)
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  (%rsi,%r14), %ymm3, %ymm3  # + A(j-1)
        vmulpd  %ymm14, %ymm3, %ymm3     # t2
        vaddpd  %ymm3, %ymm2, %ymm2      # t1 + t2

        vmovupd 8(%rsi), %ymm3           # A(k+1)
        vsubpd  %ymm1, %ymm3, %ymm3
        vaddpd  -8(%rsi), %ymm3, %ymm3   # + A(k-1)
        vmulpd  %ymm14, %ymm3, %ymm3     # t3
        vaddpd  %ymm3, %ymm2, %ymm2      # + t3

        vaddpd  %ymm0, %ymm2, %ymm2      # + c
        vmovupd %ymm2, (%rdi)

        add     $32, %rsi
        add     $32, %rdi
        sub     $4, %rdx
        jmp     .Lk_vec

        # ---- scalar tail ----
.Lk_tail:
        test    %rdx, %rdx
        jz      .Lk_done

        vmovsd  (%rsi), %xmm0
        vaddsd  %xmm0, %xmm0, %xmm1
        vmovsd  (%rsi,%r12), %xmm2
        vsubsd  %xmm1, %xmm2, %xmm2
        vaddsd  (%rsi,%r13), %xmm2, %xmm2
        vmulsd  %xmm14, %xmm2, %xmm2
        vmovsd  (%rsi,%r11), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  (%rsi,%r14), %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vmovsd  8(%rsi), %xmm3
        vsubsd  %xmm1, %xmm3, %xmm3
        vaddsd  -8(%rsi), %xmm3, %xmm3
        vmulsd  %xmm14, %xmm3, %xmm3
        vaddsd  %xmm3, %xmm2, %xmm2
        vaddsd  %xmm0, %xmm2, %xmm2
        vmovsd  %xmm2, (%rdi)

        add     $8, %rsi
        add     $8, %rdi
        dec     %rdx
        jmp     .Lk_tail

.Lk_done:
        inc     %rcx
        jmp     .Lj_loop

.Lj_done:
        inc     %rbx
        jmp     .Li_loop

.Li_done:
        xchg    %r8, %r9                  # swap src and dst
        dec     %r15
        jmp     .Lsweep

.Ldone:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   heat3d, .-heat3d

        .section .rodata
        .align  8
.LC_0125:
        .quad   0x3FC0000000000000        # 0.125

        .section .note.GNU-stack,"",@progbits
