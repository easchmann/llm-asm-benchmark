.globl lower_bound

.text

lower_bound:
    # Save callee-saved registers
    pushq %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15

    # Store arguments in callee-saved registers
    movq %rdi, %rbx          # rbx = n
    movq %rsi, %r12          # r12 = sorted
    movq %rdx, %r13          # r13 = q
    movq %rcx, %r14          # r14 = keys
    movq %r8, %r15           # r15 = idx

    # Outer loop over keys
    xorq %r11, %r11          # t = 0

.Louter_loop:
    cmpq %r13, %r11          # while (t < q)
    jge .Ldone

    # Load key = keys[t]
    movq (%r14, %r11, 8), %r9   # r9 = key

    # Check if n == 8 (special AVX2 case)
    cmpq $8, %rbx
    jne .Lscalar_search

    # ---- AVX2 path for n == 8 ----
    vmovdqu (%r12), %ymm0        # load 8 longs from sorted
    vpbroadcastq %r9, %ymm1      # broadcast key
    vpcmpgtq %ymm0, %ymm1, %ymm2 # key > sorted[i]  (i.e., sorted[i] < key)
    vpcmpeqq %ymm0, %ymm1, %ymm3 # sorted[i] == key
    vpor %ymm2, %ymm3, %ymm4     # sorted[i] >= key
    vpmovmskb %ymm4, %eax        # extract byte mask (32 bits, but we care about low 8)
    andl $0xff, %eax             # keep only first 8 bits

    # Find first set bit
    bsfl %eax, %eax              # index of first set bit
    jnz .Lstore_result           # if ZF=0, we found a bit → store that index
    movq %rbx, %rax              # if no bit set, answer = n (8)
    jmp .Lstore_result

.Lscalar_search:
    # ---- Scalar binary search ----
    xorl %eax, %eax              # lo = 0
    movq %rbx, %rdx              # hi = n

.Lbin_loop:
    cmpq %rdx, %rax              # while (lo < hi)
    jge .Lstore_result

    # mid = lo + (hi - lo) / 2
    movq %rdx, %rbp
    subq %rax, %rbp              # rbp = hi - lo
    shrq %rbp                    # rbp = (hi - lo) / 2
    addq %rax, %rbp              # rbp = lo + (hi - lo)/2 = mid

    # compare sorted[mid] with key
    movq (%r12, %rbp, 8), %r10   # r10 = sorted[mid]
    cmpq %r9, %r10               # sorted[mid] < key?
    jge .Lset_hi
    # sorted[mid] < key → lo = mid + 1
    leaq 1(%rbp), %rax
    jmp .Lbin_loop

.Lset_hi:
    # sorted[mid] >= key → hi = mid
    movq %rbp, %rdx
    jmp .Lbin_loop

.Lstore_result:
    # Store result (rax) into idx[t]
    movq %rax, (%r15, %r11, 8)

    # Increment t and loop
    incq %r11
    jmp .Louter_loop

.Ldone:
    # Restore callee-saved registers
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
