.globl popcount
.text

# void popcount(long n, const unsigned long *a, long *counts)
# rdi = n, rsi = a, rdx = counts
popcount:
    test    %rdi, %rdi
    jle     .Ldone                  # if n <= 0, return

    xor     %eax, %eax              # i = 0
.Lloop:
    movq    (%rsi,%rax,8), %rcx     # v = a[i]
    xor     %r8d, %r8d              # c = 0

    # Count set bits using popcnt instruction (SSE4.2 / POPCNT)
    # But since only SSE2/AVX/AVX2 allowed, we'll use the classic loop:
.Lcount:
    test    %rcx, %rcx
    jz      .Lstore
    lea     -1(%rcx), %r9
    and     %r9, %rcx
    inc     %r8d
    jmp     .Lcount

.Lstore:
    movq    %r8, (%rdx,%rax,8)      # counts[i] = c
    inc     %rax                    # i++
    cmp     %rdi, %rax
    jl      .Lloop

.Ldone:
    ret
