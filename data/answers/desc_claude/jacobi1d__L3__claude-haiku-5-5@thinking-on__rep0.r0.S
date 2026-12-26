# void jacobi1d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI. rdi=tsteps, rsi=n, rdx=A, rcx=B.
# Uses only SSE2 (no AVX-512, no external calls).

        .section .rodata
        .align 16
.Lthree:
        .double 3.0, 3.0

        .text
        .globl jacobi1d
        .type  jacobi1d, @function

# sweep src, dst
#   for i in 1 .. n-2:  dst[i] = (src[i-1] + src[i] + src[i+1]) / 3.0
# Clobbers: rax, r8, xmm0-xmm2.  Preserves: rdx, rcx, rsi, rdi, r10, r11, xmm7.
# r11 must hold n-2 (last interior index); xmm7 must hold {3.0, 3.0}.
        .macro sweep s, d
        mov     $1, %rax                  # i = 1
1:                                        # packed loop: handles i and i+1
        lea     1(%rax), %r8              # r8 = i+1
        cmp     %r11, %r8
        jg      2f                        # i+1 > n-2 -> go to scalar tail
        movupd  -8(\s,%rax,8), %xmm0      # src[i-1], src[i]
        movupd  (\s,%rax,8), %xmm1        # src[i],   src[i+1]
        movupd  8(\s,%rax,8), %xmm2       # src[i+1], src[i+2]
        addpd   %xmm1, %xmm0              # (src[i-1]+src[i]) ...
        addpd   %xmm2, %xmm0              # ... + src[i+1]
        divpd   %xmm7, %xmm0              # / 3.0
        movupd  %xmm0, (\d,%rax,8)
        add     $2, %rax
        jmp     1b
2:                                        # scalar tail: at most one element
        cmp     %r11, %rax
        jg      3f
        movsd   -8(\s,%rax,8), %xmm0
        addsd   (\s,%rax,8), %xmm0
        addsd   8(\s,%rax,8), %xmm0
        divsd   %xmm7, %xmm0              # low lane holds 3.0
        movsd   %xmm0, (\d,%rax,8)
        inc     %rax
        jmp     2b
3:
        .endm

jacobi1d:
        test    %rdi, %rdi
        jle     .Ldone                    # tsteps < 1: nothing to do
        cmp     $3, %rsi
        jl      .Ldone                    # n < 3: no interior (defensive)

        movapd  .Lthree(%rip), %xmm7      # {3.0, 3.0}
        lea     -2(%rsi), %r11            # r11 = n-2
        mov     %rdi, %r10                # time-step counter

.Louter:
        sweep   %rdx, %rcx                # B[i] from A
        sweep   %rcx, %rdx                # A[i] from B
        dec     %r10
        jnz     .Louter

.Ldone:
        ret
        .size   jacobi1d, .-jacobi1d

        .section .note.GNU-stack,"",@progbits
