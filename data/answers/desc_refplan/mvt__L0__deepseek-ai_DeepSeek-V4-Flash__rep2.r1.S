/* mvt.S - Matrix-Vector multiply with transpose */
.globl mvt

mvt:
    /* System V: rdi=n, rsi=x1, rdx=x2, rcx=y_1, r8=y_2, r9=A */
    test    %rdi, %rdi
    jle     .Ldone

    /* rax = n & -4  (number of elements for vector loop) */
    mov     %rdi, %rax
    and     $-4, %rax

    /* r10 = i (row index) */
    xor     %r10d, %r10d

.Lrow_loop:
    cmp     %rdi, %r10
    jge     .Ldone

    /* Clear xmm0 for x1 dot-product scalar accumulator */
    vxorpd  %xmm0, %xmm0, %xmm0

    /* Broadcast y_2[i] into ymm3 */
    lea     (%r8, %r10, 8), %r11
    vbroadcastsd (%r11), %ymm3

    /* r11 = j (column index) */
    xor     %r11d, %r11d

    /* Vector part: loop while j < rax (multiple of 4) */
    test    %rax, %rax
    je      .Lscalar_pre

    /* Clear ymm2 for vector dot-product accumulation */
    vxorpd  %ymm2, %ymm2, %ymm2

.Lvector_loop:
    cmpq    %rax, %r11
    jge     .Lvector_done

    /* Load A[i][j..j+3] into ymm4 */
    vmovupd (%r9, %r11, 8), %ymm4

    /* Load y_1[j..j+3] into ymm5 */
    vmovupd (%rcx, %r11, 8), %ymm5

    /* ymm2 += A * y_1 */
    vmulpd  %ymm5, %ymm4, %ymm5
    vaddpd  %ymm5, %ymm2, %ymm2

    /* x2[j..j+3] += A * y_2[i] */
    vmulpd  %ymm3, %ymm4, %ymm5
    vmovupd (%rdx, %r11, 8), %ymm4
    vaddpd  %ymm5, %ymm4, %ymm4
    vmovupd %ymm4, (%rdx, %r11, 8)

    /* Next 4 columns */
    add     $4, %r11
    jmp     .Lvector_loop

.Lvector_done:
    /* Reduce ymm2 to scalar in xmm0 */
    vextractf128 $1, %ymm2, %xmm1
    vaddpd  %xmm1, %xmm2, %xmm0
    vpermilpd $1, %xmm0, %xmm1
    vaddsd  %xmm1, %xmm0, %xmm0

.Lscalar_pre:
    cmpq    %rdi, %r11
    jge     .Lscalar_done

.Lscalar_loop:
    /* Load A[i][j] into xmm1 */
    movsd   (%r9, %r11, 8), %xmm1

    /* x1 dot: sum += A * y_1[j] */
    movsd   (%rcx, %r11, 8), %xmm2
    mulsd   %xmm1, %xmm2
    addsd   %xmm2, %xmm0

    /* x2[j] += A * y_2[i] */
    movsd   (%rdx, %r11, 8), %xmm2
    mulsd   %xmm3, %xmm1
    addsd   %xmm1, %xmm2
    movsd   %xmm2, (%rdx, %r11, 8)

    inc     %r11
    cmp     %rdi, %r11
    jl      .Lscalar_loop

.Lscalar_done:
    /* x1[i] += sum */
    addsd   (%rsi, %r10, 8), %xmm0
    movsd   %xmm0, (%rsi, %r10, 8)

    /* Advance A row pointer by n*8 */
    lea     (%r9, %rdi, 8), %r9

    /* next i */
    inc     %r10
    jmp     .Lrow_loop

.Ldone:
    vzeroupper
    ret
