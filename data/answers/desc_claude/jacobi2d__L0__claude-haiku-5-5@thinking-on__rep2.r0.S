# void jacobi2d(long tsteps, long n, double *A, double *B)
# System V AMD64 ABI: rdi=tsteps, rsi=n, rdx=A, rcx=B
#
# Each sweep computes, for every interior element,
#   ((((c + left) + right) + down) + up) * 0.2
# in the same order as the C source. Each SIMD lane performs the same IEEE
# operations as the scalar code, so results are bit-identical. Four j-elements
# are processed per iteration with AVX, and a scalar loop handles the remainder.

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

        lea     (%rdi,%rdi), %r12       # r12 = 2*tsteps (one count per sweep)
        lea     -1(%rsi), %r13          # r13 = n-1 (exclusive upper bound)
        lea     (,%rsi,8), %r14         # r14 = row stride in bytes (n*8)
        mov     %rdx, %r15              # r15 = current source matrix
        mov     %rcx, %rbx              # rbx = current destination matrix
        vbroadcastsd .LC0(%rip), %ymm1  # ymm1 = {0.2, 0.2, 0.2, 0.2}

outer:
        test    %r12, %r12
        jz      done

        # Row pointers for i = 1:
        #   rbp = source row i-1, r8 = source row i,
        #   r9  = source row i+1, r10 = destination row i
        mov     $1, %edi                # rdi = i
        lea     (%r15,%r14), %r8
        mov     %r15, %rbp
        lea     (%r8,%r14), %r9
        lea     (%rbx,%r14), %r10

row:
        cmp     %r13, %rdi
        jae     sweep_end
        mov     $1, %esi                # rsi = j

vec:                                    # process 4 columns at a time
        lea     4(%rsi), %rax
        cmp     %r13, %rax
        ja      tail
        vmovupd (%r8,%rsi,8), %ymm0                 # c
        vaddpd  -8(%r8,%rsi,8), %ymm0, %ymm0        # + left
        vaddpd  8(%r8,%rsi,8), %ymm0, %ymm0         # + right
        vaddpd  (%r9,%rsi,8), %ymm0, %ymm0          # + down
        vaddpd  (%rbp,%rsi,8), %ymm0, %ymm0         # + up
        vmulpd  %ymm1, %ymm0, %ymm0
        vmovupd %ymm0, (%r10,%rsi,8)
        add     $4, %rsi
        jmp     vec

tail:                                   # remaining columns, one at a time
        cmp     %r13, %rsi
        jae     rowend
        vmovsd  (%r8,%rsi,8), %xmm0
        vaddsd  -8(%r8,%rsi,8), %xmm0, %xmm0
        vaddsd  8(%r8,%rsi,8), %xmm0, %xmm0
        vaddsd  (%r9,%rsi,8), %xmm0, %xmm0
        vaddsd  (%rbp,%rsi,8), %xmm0, %xmm0
        vmulsd  %xmm1, %xmm0, %xmm0
        vmovsd  %xmm0, (%r10,%rsi,8)
        inc     %rsi
        jmp     tail

rowend:
        add     %r14, %rbp
        add     %r14, %r8
        add     %r14, %r9
        add     %r14, %r10
        inc     %rdi
        jmp     row

sweep_end:
        xchg    %r15, %rbx              # destination becomes next source
        dec     %r12
        jmp     outer

done:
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
.LC0:
        .double 0.2

        .section .note.GNU-stack,"",@progbits
