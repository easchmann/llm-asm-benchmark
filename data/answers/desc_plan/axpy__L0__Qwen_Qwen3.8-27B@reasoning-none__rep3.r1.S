.text
.globl axpy
.type axpy, @function

axpy:
    # System V calling convention for:
    # void axpy(long n, double a, const double *x, double *y)
    #
    # rdi  = n
    # xmm0 = a (double passed in xmm0)
    # rsi  = x
    # rdx  = y

    movq rdi, r8          # r8 = n (counter)

    # Broadcast a to both double lanes of xmm1
    movapd xmm1, xmm0
    shufpd $0x11, xmm1, xmm1   # xmm1 = [a, a]

    # Handle tail if n is odd
    testq $1, r8
    je .Lmain_loop

    # Process first element scalarly: y[0] = a * x[0] + y[0]
    movsd xmm2, (rsi)       # xmm2 = x[0]
    mulsd xmm2, xmm1        # xmm2 = a * x[0]
    addsd xmm2, (rdx)       # xmm2 = a*x[0] + y[0]
    movsd (rdx), xmm2       # y[0] = xmm2

    addq $8, rsi            # x += 8
    addq $8, rdx            # y += 8
    subq $1, r8             # n -= 1

.Lmain_loop:
    testq r8, r8
    jle .Ldone

    # Vector loop: process 2 elements at a time
.Lloop:
    movupd xmm2, (rsi)      # load x[0], x[1]
    movupd xmm3, (rdx)      # load y[0], y[1]
    mulpd xmm2, xmm1        # xmm2 = [a*x[0], a*x[1]]
    addpd xmm2, xmm3        # xmm2 = [a*x[0]+y[0], a*x[1]+y[1]]
    movupd (rdx), xmm2      # store back to y

    addq $16, rsi           # x += 16
    addq $16, rdx           # y += 16
    subq $2, r8             # n -= 2

    testq r8, r8
    jg .Lloop

.Ldone:
    ret

.size axpy, .-axpy
