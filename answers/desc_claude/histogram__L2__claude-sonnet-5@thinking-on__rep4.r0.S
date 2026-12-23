    .text
    .globl histogram
    .type histogram, @function
histogram:
    # Arguments (SysV AMD64 ABI):
    #   rdi = n
    #   rsi = data
    #   rdx = nbins
    #   rcx = hist
    #
    # Algorithm:
    #   1. Zero out hist[0..nbins-1]
    #   2. For each i in [0, n): hist[data[i]]++

    mov %rdi, %r11      # r11 = n        (save, rdi will be clobbered by rep stosq)
    mov %rsi, %r10      # r10 = data ptr (save)
    mov %rdx, %r9       # r9  = nbins    (save, also used as count for zeroing)
    mov %rcx, %r8       # r8  = hist ptr (save original base for indexing later)

    # --- Zero the histogram array ---
    mov %r8, %rdi       # rdi = hist pointer (destination for stosq)
    mov %r9, %rcx       # rcx = count = nbins
    xor %eax, %eax      # rax = 0
    rep stosq           # store nbins zero quadwords at hist[0..nbins-1]

    # --- Main accumulation loop ---
    xor %rcx, %rcx       # rcx = i = 0
.Lloop:
    cmp %r11, %rcx        # compare i with n
    jge .Ldone            # if i >= n, done

    mov (%r10,%rcx,8), %rax   # rax = data[i]
    incq (%r8,%rax,8)         # hist[data[i]]++

    inc %rcx
    jmp .Lloop

.Ldone:
    ret

    .size histogram, .-histogram
