    .text

    .globl  prefix_sum
    .type   prefix_sum, @function
prefix_sum:
    /* SysV ABI: rdi = n (>= 1), rsi = const long *a, rdx = long *out */
    push    %r12
    push    %rbx
    sub     $4096, %rsp

    vpxor   %ymm15, %ymm15, %ymm15     /* zero vector (used to inject zeros) */
    xor     %r8, %r8                    /* r8 = running total (carry) */
    mov     %rdi, %r9
    shr     $3, %r9                     /* r9 = number of full 8-element blocks */

    /*
     * Blocked two phase scan:
     *   phase A: per 8-element block compute the in-block prefix sums
     *            (independent between blocks) and record the block total
     *   phase B: prefix sums of the block totals (short scalar chain)
     *   phase C: add the carry of each block to its elements (vectorized)
     * The final n % 8 elements are handled with a scalar tail loop.
     */
.Lchunk_next:
    test    %r9, %r9
    jz      .Ltail

    mov     %r9, %rbx
    cmp     $512, %rbx
    jle     .Lblk_cnt_ready
    mov     $512, %rbx                  /* chunk = up to 512 blocks = 4096 elements */
.Lblk_cnt_ready:
    sub     %rbx, %r9

    mov     %rdx, %r12                  /* chunk start in out */
    mov     %rsp, %r10                  /* buffer cursor (512 qwords at (%rsp)) */
    mov     %rbx, %rcx

    /* ---------- phase A: in-block scan ---------- */
.Lscan:
    vmovdqu (%rsi), %ymm0
    vmovdqu 32(%rsi), %ymm1

    /* ymm0 = [x0 x1 x2 x3] -- shift left by 2 lanes via vperm2i128 */
    vperm2i128 $0x08, %ymm0, %ymm0, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0

    /* shift left by 1 lane (vpermq gives [y3 y0 y1 y2], blend zeroes lane 0) */
    vpermq  $0x93, %ymm0, %ymm2
    vblendpd $0x01, %ymm15, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm0, %ymm0                /* p0..p3 */
    vmovdqu %ymm0, (%rdx)

    /* carry p3 into the high half */
    vpermq  $0xff, %ymm0, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1

    vperm2i128 $0x08, %ymm1, %ymm1, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1
    vpermq  $0x93, %ymm1, %ymm2
    vblendpd $0x01, %ymm15, %ymm2, %ymm2
    vpaddq  %ymm2, %ymm1, %ymm1                /* p4..p7 */
    vmovdqu %ymm1, 32(%rdx)

    /* block total = lane 3 of the scanned high half */
    vpermq  $0xff, %ymm1, %ymm3
    vmovq   %xmm3, %rax
    mov     %rax, (%r10)

    add     $64, %rsi
    add     $64, %rdx
    add     $8, %r10
    dec     %rcx
    jnz     .Lscan

    /* ---------- phase B: carry prefix sums ---------- */
    mov     %rsp, %r10
    mov     %rbx, %rcx
.Lcarry:
    mov     (%r10), %rax                    /* block total */
    mov     %r8, (%r10)                     /* store carry for this block */
    add     %rax, %r8
    add     $8, %r10
    dec     %rcx
    jnz     .Lcarry

    /* ---------- phase C: distribute the carries ---------- */
    mov     %r12, %rdx
    mov     %rsp, %r10
    mov     %rbx, %rcx
.Ladd:
    mov     (%r10), %rax
    vpbroadcastq %rax, %ymm0
    vpaddq  (%rdx), %ymm0, %ymm1
    vpaddq  32(%rdx), %ymm0, %ymm2
    vmovdqu %ymm1, (%rdx)
    vmovdqu %ymm2, 32(%rdx)
    add     $64, %rdx
    add     $8, %r10
    dec     %rcx
    jnz     .Ladd

    jmp     .Lchunk_next

    /* ---------- scalar tail for n % 8 elements ---------- */
.Ltail:
    mov     %rdi, %rcx
    and     $7, %rcx
    jz      .Ldone
.Ltailloop:
    mov     (%rsi), %rax
    add     %r8, %rax
    mov     %rax, (%rdx)
    mov     %rax, %r8
    add     $8, %rsi
    add     $8, %rdx
    dec     %rcx
    jnz     .Ltailloop

.Ldone:
    add     $4096, %rsp
    pop     %rbx
    pop     %r12
    ret

    .size   prefix_sum, .-prefix_sum

    .section .note.GNU-stack,"",@progbits
