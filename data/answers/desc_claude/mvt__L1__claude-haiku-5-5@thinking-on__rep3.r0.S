# mvt: x1[i] += sum_j A[i*n+j]*y_1[j];  x2[i] += sum_j A[j*n+i]*y_2[j]
# Uses AVX (VEX-encoded SSE2-style ops) only. No FMA, no AVX-512, no calls.
#
# void mvt(long n, double *x1, double *x2, const double *y_1,
#          const double *y_2, const double *A)
#
# Register use after prologue:
#   r10 = n        r11 = x1       rbx = x2
#   r12 = y_1      r13 = y_2      r14 = A
#   r15 = row ptr  rbp = outer index  rax = inner index
#   rsi = n & -4   rdx = n & -16

        .text
        .globl  mvt
        .type   mvt, @function

mvt:
        push    %rbx
        push    %rbp
        push    %r12
        push    %r13
        push    %r14
        push    %r15

        mov     %rdi, %r10              # n
        mov     %rsi, %r11              # x1
        mov     %rdx, %rbx              # x2
        mov     %rcx, %r12              # y_1
        mov     %r8,  %r13              # y_2
        mov     %r9,  %r14              # A

        mov     %r10, %rsi
        and     $-4,  %rsi              # rsi = n & ~3
        mov     %r10, %rdx
        and     $-16, %rdx              # rdx = n & ~15

        # ---------------- Part 1: x1[i] += row_i . y_1 ----------------
        xor     %ebp, %ebp
        mov     %r14, %r15
row1:
        cmp     %r10, %rbp
        jge     part2_init

        vxorpd  %ymm0, %ymm0, %ymm0
        vxorpd  %ymm1, %ymm1, %ymm1
        vxorpd  %ymm2, %ymm2, %ymm2
        vxorpd  %ymm3, %ymm3, %ymm3
        xor     %eax, %eax

loop16:
        cmp     %rdx, %rax
        jge     red16
        vmovupd (%r15,%rax,8), %ymm4
        vmulpd  (%r12,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        vmovupd 32(%r15,%rax,8), %ymm5
        vmulpd  32(%r12,%rax,8), %ymm5, %ymm5
        vaddpd  %ymm5, %ymm1, %ymm1
        vmovupd 64(%r15,%rax,8), %ymm6
        vmulpd  64(%r12,%rax,8), %ymm6, %ymm6
        vaddpd  %ymm6, %ymm2, %ymm2
        vmovupd 96(%r15,%rax,8), %ymm7
        vmulpd  96(%r12,%rax,8), %ymm7, %ymm7
        vaddpd  %ymm7, %ymm3, %ymm3
        add     $16, %rax
        jmp     loop16

red16:
        vaddpd  %ymm1, %ymm0, %ymm0
        vaddpd  %ymm3, %ymm2, %ymm2
        vaddpd  %ymm2, %ymm0, %ymm0

loop4:
        cmp     %rsi, %rax
        jge     red4
        vmovupd (%r15,%rax,8), %ymm4
        vmulpd  (%r12,%rax,8), %ymm4, %ymm4
        vaddpd  %ymm4, %ymm0, %ymm0
        add     $4, %rax
        jmp     loop4

red4:
        vextractf128 $1, %ymm0, %xmm1
        vaddpd  %xmm1, %xmm0, %xmm0
        vunpckhpd %xmm0, %xmm0, %xmm1
        vaddsd  %xmm1, %xmm0, %xmm0     # xmm0[0] = partial dot product

loop1:
        cmp     %r10, %rax
        jge     rowdone
        vmovsd  (%r15,%rax,8), %xmm4
        vmulsd  (%r12,%rax,8), %xmm4, %xmm4
        vaddsd  %xmm4, %xmm0, %xmm0
        inc     %rax
        jmp     loop1

rowdone:
        vaddsd  (%r11,%rbp,8), %xmm0, %xmm0
        vmovsd  %xmm0, (%r11,%rbp,8)
        mov     %r10, %rdi
        shl     $3, %rdi                # row stride in bytes
        add     %rdi, %r15
        inc     %rbp
        jmp     row1

        # ---------------- Part 2: x2 += A^T * y_2 ----------------
        # Computed as a row sweep: for each j, x2[i] += y_2[j] * A[j][i].
        # This is the same sum, accumulated in a different order.
part2_init:
        xor     %ebp, %ebp
        mov     %r14, %r15
row2:
        cmp     %r10, %rbp
        jge     done

        vbroadcastsd (%r13,%rbp,8), %ymm0   # t = y_2[j]
        xor     %eax, %eax

loop2v:
        cmp     %rsi, %rax
        jge     loop2s_check
        vmovupd (%r15,%rax,8), %ymm1        # A[j][i..i+3]
        vmulpd  %ymm0, %ymm1, %ymm1
        vaddpd  (%rbx,%rax,8), %ymm1, %ymm1 # + x2[i..i+3]
        vmovupd %ymm1, (%rbx,%rax,8)
        add     $4, %rax
        jmp     loop2v

loop2s_check:
        cmp     %r10, %rax
        jge     row2done
loop2s:
        vmovsd  (%r15,%rax,8), %xmm1
        vmulsd  %xmm0, %xmm1, %xmm1
        vaddsd  (%rbx,%rax,8), %xmm1, %xmm1
        vmovsd  %xmm1, (%rbx,%rax,8)
        inc     %rax
        cmp     %r10, %rax
        jl      loop2s

row2done:
        mov     %r10, %rdi
        shl     $3, %rdi
        add     %rdi, %r15
        inc     %rbp
        jmp     row2

done:
        vzeroupper
        pop     %r15
        pop     %r14
        pop     %r13
        pop     %r12
        pop     %rbp
        pop     %rbx
        ret

        .size   mvt, .-mvt

        .section .note.GNU-stack,"",@progbits
