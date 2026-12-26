# void prefix_sum(long n, const long *a, long *out)
# GNU assembler, AT&T syntax, System V x86-64 Linux.
# Vector main loop: AVX2, 4 longs per iteration with an in-register
# Hillis-Steele scan; scalar carry carried across blocks; scalar tail.
#
# Fix relative to previous attempt: the tail loop updated the running
# carry with "add %rax, %rcx" (carry += out[i]), double-counting the
# carry already inside out[i]. Every tail element after the first got
# one extra copy of the carry entering the tail. The new carry is
# exactly the value just stored, so it must be "mov %rax, %rcx".

    .text
    .globl prefix_sum
    .type  prefix_sum, @function
prefix_sum:
    # rdi = n, rsi = a, rdx = out
    # r11 = a + 8*n                (end of scalar tail)
    # r10 = a + 8*(n & ~3)         (end of vector loop)
    lea    (%rsi,%rdi,8), %r11
    mov    %rdi, %r10
    and    $-4, %r10
    lea    (%rsi,%r10,8), %r10

    vpxor  %xmm2, %xmm2, %xmm2      # carry = 0 (kept broadcast for add)
    vpxor  %xmm3, %xmm3, %xmm3      # dedicated zero vector for blending

    cmp    %r10, %rsi
    jae    .Ltail

.Lvec:
    # ymm0 = [x0, x1, x2, x3]
    vmovdqu (%rsi), %ymm0

    # --- in-register inclusive prefix scan of the 4 qwords ---
    # step 1: addend qwords = [0, x0, x1, x2]
    vpermq  $0x90, %ymm0, %ymm1         # qwords: [x0, x0, x1, x2]
    vpblendd $0x03, %ymm3, %ymm1, %ymm1 # zero dwords 0 AND 1 -> qword0 = 0
    vpaddq  %ymm1, %ymm0, %ymm0         # [x0, x0+x1, x1+x2, x2+x3]

    # step 2: addend qwords = [0, 0, x0, x0+x1]
    vperm2i128 $0x00, %ymm0, %ymm0, %ymm1   # qwords: [P0,P1, P0,P1]
    vpblendd $0x0F, %ymm3, %ymm1, %ymm1     # zero dwords 0-3 -> qwords 0,1 = 0
    vpaddq  %ymm1, %ymm0, %ymm0
    # now ymm0 = [x0, x0+x1, x0+x1+x2, x0+x1+x2+x3]

    # add carry from all preceding blocks
    vpaddq  %ymm2, %ymm0, %ymm0

    vmovdqu %ymm0, (%rdx)

    # new carry = inclusive total of this block (lane 3)
    vextracti128 $1, %ymm0, %xmm1
    vpextrq $1, %xmm1, %rcx
    vmovq   %rcx, %xmm2
    vpbroadcastq %xmm2, %ymm2

    addq    $32, %rsi
    addq    $32, %rdx
    cmp     %r10, %rsi
    jb      .Lvec

.Ltail:
    # materialize the running carry in a GPR
    vpextrq $0, %xmm2, %rcx
    cmp     %r11, %rsi
    jae     .Ldone

.Ltail_loop:
    mov     (%rsi), %rax
    add     %rcx, %rax          # rax = carry + a[i] = out[i]
    mov     %rax, (%rdx)
    mov     %rax, %rcx          # new carry = the value just stored (FIXED)
    addq    $8, %rsi
    addq    $8, %rdx
    cmp     %r11, %rsi
    jb      .Ltail_loop

.Ldone:
    vzeroupper
    ret

    .size prefix_sum, .-prefix_sum
