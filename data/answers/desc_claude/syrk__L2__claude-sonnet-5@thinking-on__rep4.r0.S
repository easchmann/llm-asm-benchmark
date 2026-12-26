# void syrk(long n, long m, double alpha, double beta, double *C, const double *A)
#
# SysV AMD64 calling convention:
#   rdi = n
#   rsi = m
#   xmm0 = alpha
#   xmm1 = beta
#   rdx = C
#   rcx = A
#
# C = alpha * A * A^T + beta * C, only lower triangle (j <= i) of C updated.

.text
.globl syrk
.type syrk, @function
syrk:
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15

    mov     %rdi, %r12          # r12 = n
    mov     %rsi, %r13          # r13 = m
    mov     %rdx, %r14          # r14 = C
    mov     %rcx, %r15          # r15 = A

    xor     %rbx, %rbx          # i = 0

.Li_loop:
    cmp     %r12, %rbx
    jge     .Li_done

    xor     %r8, %r8            # j = 0

.Lj_loop:
    cmp     %rbx, %r8
    jg      .Lj_done            # while j <= i

    # pA_i = A + i*m*8
    mov     %rbx, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r9

    # pA_j = A + j*m*8
    mov     %r8, %rax
    imul    %r13, %rax
    lea     (%r15,%rax,8), %r10

    vxorpd  %xmm2, %xmm2, %xmm2     # scalar accumulator
    vxorpd  %ymm3, %ymm3, %ymm3     # vector accumulator
    xor     %r11, %r11              # k = 0

    mov     %r13, %rax
    and     $-4, %rax                # limit = m rounded down to multiple of 4
    mov     %rax, %rcx

.Lk_vec_loop:
    cmp     %rcx, %r11
    jge     .Lk_vec_done
    vmovupd (%r9,%r11,8), %ymm4
    vmovupd (%r10,%r11,8), %ymm5
    vmulpd  %ymm5, %ymm4, %ymm4
    vaddpd  %ymm4, %ymm3, %ymm3
    add     $4, %r11
    jmp     .Lk_vec_loop

.Lk_vec_done:
    vextractf128 $1, %ymm3, %xmm6
    vaddpd  %xmm6, %xmm3, %xmm3
    vhaddpd %xmm3, %xmm3, %xmm3
    vmovapd %xmm3, %xmm2

.Lk_tail_loop:
    cmp     %r13, %r11
    jge     .Lk_tail_done
    vmovsd  (%r9,%r11,8), %xmm4
    vmovsd  (%r10,%r11,8), %xmm5
    vmulsd  %xmm5, %xmm4, %xmm4
    vaddsd  %xmm4, %xmm2, %xmm2
    inc     %r11
    jmp     .Lk_tail_loop

.Lk_tail_done:
    # address of C[i*n+j]
    mov     %rbx, %rax
    imul    %r12, %rax
    add     %r8, %rax
    lea     (%r14,%rax,8), %rax

    vmulsd  %xmm0, %xmm2, %xmm2      # alpha*sum
    vmovsd  (%rax), %xmm6
    vmulsd  %xmm1, %xmm6, %xmm6      # beta*C
    vaddsd  %xmm6, %xmm2, %xmm2
    vmovsd  %xmm2, (%rax)

    inc     %r8
    jmp     .Lj_loop

.Lj_done:
    inc     %rbx
    jmp     .Li_loop

.Li_done:
    vzeroupper
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    ret

.size syrk, .-syrk
