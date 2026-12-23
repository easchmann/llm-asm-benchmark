.globl trmv
.text

# void trmv(long n, const double *L, const double *x, double *y)
# rdi = n, rsi = L, rdx = x, rcx = y

trmv:
    # For each i in [0, n):
    #   sum = 0
    #   for j in [0, i]:
    #       sum += L[i*n + j] * x[j]
    #   y[i] = sum

    xorl %r8d, %r8d            # i = 0
.Louter:
    cmpq %rdi, %r8            # if i >= n, done
    jge .Lend

    leaq (%r8,%r8,8), %r9     # 9*i, will use later
    leaq (%r8,%r9,2), %r9     # 19*i, not needed
    # Better: compute row offset = i*n
    movq %r8, %r10
    imulq %rdi, %r10          # row_start = i*n
    leaq (%rsi,%r10,8), %r11  # pointer to L[i][0]

    xorl %r9d, %r9d           # j = 0
    xorpd %xmm0, %xmm0        # sum = 0.0

.Linner:
    cmpq %r8, %r9             # if j > i, done
    jg .Lstore

    movsd (%r11,%r9,8), %xmm1 # L[i][j]
    mulsd (%rdx,%r9,8), %xmm1 # L[i][j] * x[j]
    addsd %xmm1, %xmm0        # sum += ...

    incq %r9
    jmp .Linner

.Lstore:
    movsd %xmm0, (%rcx,%r8,8) # y[i] = sum
    incq %r8
    jmp .Louter

.Lend:
    ret
