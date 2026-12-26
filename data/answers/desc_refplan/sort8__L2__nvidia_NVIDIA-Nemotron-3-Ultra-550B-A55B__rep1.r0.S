.section .text
.globl sort8
.type sort8, @function

sort8:
    /* rdi = n (number of elements), rsi = a (array pointer) */
    /* n is a positive multiple of 8; convert to group count */
    shrq    $3, %rdi                # rdi = n / 8 (number of groups)
    testq   %rdi, %rdi
    jz      .Lreturn                # no groups, return

.Lgroup_loop:
    /* Insertion sort on 8 elements at (%rsi) */
    movq    $1, %rcx                # i = 1

.Louter_loop:
    /* key = a[i] */
    movq    (%rsi,%rcx,8), %rax     # load a[i] into key (rax)

    /* j = i - 1 */
    leaq    -1(%rcx), %rdx          # j = i - 1

.Linner_loop:
    /* while j >= 0 */
    testq   %rdx, %rdx
    jl      .Linsert_key            # if j < 0, exit inner loop

    /* if a[j] <= key (signed), exit inner loop */
    cmpq    %rax, (%rsi,%rdx,8)     # compare a[j] with key
    jle     .Linsert_key            # a[j] <= key -> done shifting

    /* a[j] > key: shift a[j] to a[j+1] */
    movq    (%rsi,%rdx,8), %r8      # temp = a[j]
    movq    %r8, 8(%rsi,%rdx,8)     # a[j+1] = temp

    /* j-- */
    decq    %rdx
    jmp     .Linner_loop

.Linsert_key:
    /* store key at a[j+1] */
    leaq    1(%rdx), %r8            # r8 = j + 1 (0 when j == -1)
    movq    %rax, (%rsi,%r8,8)      # a[j+1] = key

    /* next i */
    incq    %rcx
    cmpq    $8, %rcx
    jne     .Louter_loop            # loop while i < 8

    /* advance to next group (64 bytes = 8 * 8) */
    addq    $64, %rsi
    decq    %rdi
    jnz     .Lgroup_loop

.Lreturn:
    ret
