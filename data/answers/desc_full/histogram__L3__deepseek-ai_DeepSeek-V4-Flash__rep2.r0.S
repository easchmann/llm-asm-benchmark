.globl histogram
.text

histogram:
    # Arguments:
    #   rdi = n
    #   rsi = data pointer
    #   rdx = nbins
    #   rcx = hist pointer

    # Zero out the histogram array
    xor     eax, eax
    test    rdx, rdx
    jle     .Ldone               # if nbins <= 0, nothing to do

.Lzero_hist:
    mov     QWORD PTR [rcx + 8*rax], 0
    inc     rax
    cmp     rax, rdx
    jl      .Lzero_hist

    # Main counting loop
    xor     eax, eax             # i = 0
    test    rdi, rdi
    jle     .Ldone               # if n <= 0, done

.Lloop:
    mov     r8, [rsi + 8*rax]    # value = data[i]
    inc     QWORD PTR [rcx + 8*r8]  # hist[value]++
    inc     rax                  # i++
    cmp     rax, rdi
    jl      .Lloop

.Ldone:
    ret
