/* spark_shockdetect(long n, const double *q, double tiny, long *shock)
 * System V AMD64 ABI: rdi = n, rsi = q, xmm0 = tiny, rdx = shock.
 *
 * Pass 1 stores c_k = sqrt(gamma_k * p_k / max(rho_k, tiny)) for the
 * n+2 cells (k = 0 .. n+1, cell index k-1) in a stack buffer.
 * Pass 2 evaluates the shock criterion for cells i = 0 .. n-1.
 * Cell k lives at q + 7k doubles, so for cell i the neighbours are k = i, i+2
 * and the centre is k = i+1.
 */

    .section .rodata
    .align 16
.Lhalf:     .double 0.5
.Lneg01:    .double -0.1
    .align 16
.Labsmask:  .quad 0x7fffffffffffffff, 0x7fffffffffffffff

    .text
    .globl spark_shockdetect
    .type spark_shockdetect, @function
spark_shockdetect:
    push    %rbp
    push    %rbx
    push    %r12
    push    %r13
    push    %r14
    push    %r15
    mov     %rsp, %rbp                 # saved stack pointer for restore

    # Allocate (n+2)*8 bytes for the sound-speed buffer, 16-byte aligned
    lea     16(,%rdi,8), %rax          # 8*n + 16
    sub     %rax, %rsp
    and     $-16, %rsp
    mov     %rsp, %r12                 # r12 = c buffer

    # ---------- Pass 1: sound speeds for k = 0 .. n+1 ----------
    lea     2(%rdi), %r9               # r9 = n + 2
    xor     %r8d, %r8d                 # r8 = k
.Lpass1:
    cmp     %r9, %r8
    jge     .Lpass1_done
    imul    $7, %r8, %rax              # rax = 7k (cell base in doubles)
    movsd   (%rsi,%rax,8), %xmm1       # rho
    maxsd   %xmm0, %xmm1               # max(rho, tiny)
    movsd   32(%rsi,%rax,8), %xmm2     # p
    movsd   40(%rsi,%rax,8), %xmm3     # gamma
    mulsd   %xmm3, %xmm2               # gamma * p
    divsd   %xmm1, %xmm2               # / max(rho, tiny)
    sqrtsd  %xmm2, %xmm2
    movsd   %xmm2, (%r12,%r8,8)
    inc     %r8
    jmp     .Lpass1
.Lpass1_done:

    movsd   .Lhalf(%rip), %xmm10       # 0.5
    movsd   .Lneg01(%rip), %xmm11      # -0.1
    movapd  .Labsmask(%rip), %xmm12    # sign-bit mask for fabs

    # ---------- Pass 2: shock detection for i = 0 .. n-1 ----------
    xor     %r8d, %r8d                 # r8 = i
.Lpass2:
    cmp     %rdi, %r8
    jge     .Ldone

    imul    $7, %r8, %r10              # r10 = 7i  (base of cell k=i)

    # p_{i-1} (k=i), p_i (k=i+1), p_{i+1} (k=i+2)
    movsd   32(%rsi,%r10,8), %xmm1     # p_{i-1}
    minsd   88(%rsi,%r10,8), %xmm1     # min with p_i   (7(i+1)+4 = 7i+11 -> 88 bytes)
    minsd   144(%rsi,%r10,8), %xmm1    # min with p_{i+1} (7(i+2)+4 = 7i+18 -> 144 bytes)
                                       # xmm1 = p_min

    # c_min over c[i], c[i+1], c[i+2]
    movsd   (%r12,%r8,8), %xmm2
    minsd   8(%r12,%r8,8), %xmm2
    minsd   16(%r12,%r8,8), %xmm2      # xmm2 = c_min

    # G = |0.5 * (p_{i+1} - p_{i-1})|
    movsd   144(%rsi,%r10,8), %xmm3    # p_{i+1}
    subsd   32(%rsi,%r10,8), %xmm3     # - p_{i-1}
    mulsd   %xmm10, %xmm3              # * 0.5
    andpd   %xmm12, %xmm3              # |...| -> G

    # D = 0.5 * (u_{i+1} - u_{i-1})
    movsd   120(%rsi,%r10,8), %xmm4    # u_{i+1}  (7(i+2)+1 -> 120 bytes)
    subsd   8(%rsi,%r10,8), %xmm4      # - u_{i-1} (7i+1 -> 8 bytes)
    mulsd   %xmm10, %xmm4              # -> D

    # hp = 0.5 * p_min
    movapd  %xmm1, %xmm5
    mulsd   %xmm10, %xmm5

    # rhs = -0.1 * c_min
    movapd  %xmm2, %xmm6
    mulsd   %xmm11, %xmm6

    xor     %eax, %eax
    xor     %ecx, %ecx
    comisd  %xmm5, %xmm3               # G vs hp
    setae   %al                        # al = (G >= hp)
    comisd  %xmm4, %xmm6               # rhs vs D
    setae   %cl                        # cl = (D <= rhs)
    and     %cl, %al
    mov     %rax, (%rdx,%r8,8)         # shock[i] = 0 or 1

    inc     %r8
    jmp     .Lpass2

.Ldone:
    mov     %rbp, %rsp                 # release buffer, restore stack
    pop     %r15
    pop     %r14
    pop     %r13
    pop     %r12
    pop     %rbx
    pop     %rbp
    ret
    .size spark_shockdetect, .-spark_shockdetect

    .section .note.GNU-stack,"",@progbits
