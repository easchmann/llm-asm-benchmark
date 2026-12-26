.text
.globl prefix_sum
# void prefix_sum(long n, const long *a, long *out)
# rdi = n, rsi = a, rdx = out
prefix_sum:
    xorl %eax, %eax            # i = 0
    xorq %rcx, %rcx            # total = 0

.Lloop:
    # Check if i+1 < n (i.e., at least two elements remain)
    leaq 1(%rax), %r8          # r8 = i + 1
    cmpq %rdi, %r8
    jge .Lsingle_or_done       # if i+1 >= n, go to tail/single

    # Process two consecutive elements:
    # load a[i], a[i+1] into xmm0
    movdqu (%rsi,%rax,8), %xmm0
    movdqa %xmm0, %xmm1        # copy
    pslldq $8, %xmm1           # xmm1 = [0, a[i]]
    paddq %xmm1, %xmm0         # xmm0 = [a[i], a[i]+a[i+1]]

    # Add previous running total to both elements
    movq %rcx, %xmm2           # xmm2 = [total, 0]
    punpcklqdq %xmm2, %xmm2    # xmm2 = [total, total]
    paddq %xmm2, %xmm0         # xmm0 = [total+a[i], total+a[i]+a[i+1]]

    # Store results
    movdqu %xmm0, (%rdx,%rax,8)

    # Update total = total + a[i] + a[i+1] (i.e., high element of xmm0)
    movhlps %xmm0, %xmm1       # xmm1 low = high of xmm0
    movq %xmm1, %rcx           # total = new total

    addq $2, %rax              # i += 2
    jmp .Lloop

.Lsingle_or_done:
    # i might be n (even) or n-1 (odd)
    cmpq %rdi, %rax
    jge .Ldone                 # if i >= n, done

    # Process last single element
    movq (%rsi,%rax,8), %r8
    addq %rcx, %r8
    movq %r8, (%rdx,%rax,8)

.Ldone:
    ret
