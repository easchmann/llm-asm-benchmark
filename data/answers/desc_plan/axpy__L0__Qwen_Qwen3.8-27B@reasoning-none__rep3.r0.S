/* axpy: y[i] = a * x[i] + y[i] for i in [0, n)
 *
 * System V x86-64 calling convention:
 *   rdi = n
 *   rsi = a (as a double in bits, but we need to load it)
 *   rdx = x
 *   rcx = y
 *
 * Wait, the problem says: void axpy(long n, double a, const double *x, double *y)
 * In System V, double is passed in xmm0 for SSE/AVX, but here it's a simple double.
 * Actually, the System V ABI passes the first 8 integer arguments in rdi, rsi, rdx, rcx, r8, r9, r10, r11.
 * Floating point arguments are passed in xmm0, xmm1, etc.
 * But the signature is: long n, double a, const double *x, double *y
 * So:
 *   rdi = n
 *   xmm0 = a  (since a is double)
 *   rdx = x   (the second integer argument, but wait: n is 1st, a is 2nd, x is 3rd, y is 4th)
 *   rcx = y
 *
 * However, the problem statement lists the parameters as: long n, double a, const double *x, double *y
 * So the order is:
 *   1st arg: n -> rdi
 *   2nd arg: a -> xmm0 (because it's a double, and System V passes FP in SSE registers)
 *   3rd arg: x -> rdx
 *   4th arg: y -> rcx
 *
 * Let me re-verify: In System V ABI, integer arguments are passed in rdi, rsi, rdx, rcx, r8, r9, r10, r11 in order.
 * Floating point arguments are passed in xmm0, xmm1, xmm2, ... in order.
 * Mixed: each argument goes to the next available register of its type.
 *
 * So:
 *   n (long, integer) -> rdi
 *   a (double, FP)    -> xmm0
 *   x (pointer, integer) -> rsi  (next integer register after rdi)
 *   y (pointer, integer) -> rdx  (next integer register after rsi)
 *
 * I need to fix my register mapping.
 */

.text
.globl axpy
.type axpy, @function

axpy:
    # rdi = n
    # xmm0 = a
    # rsi = x
    # rdx = y
    
    # Save n to a register for loop control
    movq rdi, r8       # r8 = n (we'll use r8 as counter)
    
    # Load a from xmm0 into xmm1 and broadcast to both lanes
    movapd xmm1, xmm0
    # xmm1 now has [a, 0] or [a, junk]? Actually movapd copies the full 128-bit value.
    # We need to broadcast a to both double lanes.
    # Use shufpd to duplicate the lower double to both lanes.
    shufpd $0x11, xmm1, xmm1  # xmm1 = [a, a]
    
    # rsi = x, rdx = y
    # Check if n is odd, handle tail (first element) if so
    testq r8, r8
    jz .Ldone
    testq $1, r8
    je .Lmain_loop
    
    # Handle first element (tail)
    # y[0] = a * x[0] + y[0]
    movsd xmm2, (rsi)       # xmm2 = x[0]
    mulsd xmm2, xmm1        # xmm2 = a * x[0]  (uses lower lane of xmm1)
    addsd xmm2, (rdx)       # xmm2 = a*x[0] + y[0]
    movsd (rdx), xmm2       # y[0] = xmm2
    
    addq $8, rsi            # x += 8
    addq $8, rdx            # y += 8
    decq r8                 # n -= 1
    
.Lmain_loop:
    # Now r8 is even (or 0)
    testq r8, r8
    jle .Ldone
    
    # Vector loop: process 2 elements at a time
.Lloop:
    # Load x[0], x[1] relative to rsi
    movupd xmm2, (rsi)
    # Load y[0], y[1] relative to rdx
    movupd xmm3, (rdx)
    # Multiply x by a (broadcasted in xmm1)
    mulpd xmm2, xmm1
    # Add y
    addpd xmm2, xmm3
    # Store result to y
    movupd (rdx), xmm2
    
    # Advance pointers by 16 bytes (2 doubles)
    addq $16, rsi
    addq $16, rdx
    # Decrement n by 2
    subq $2, r8
    
    testq r8, r8
    jg .Lloop
    
.Ldone:
    ret

.size axpy, .-axpy
