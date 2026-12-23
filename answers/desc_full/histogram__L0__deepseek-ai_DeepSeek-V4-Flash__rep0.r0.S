.file "histogram.s"
.text
.globl histogram
.type histogram, @function

# void histogram(long n, const long *data, long nbins, long *hist)
# rdi = n, rsi = data, rdx = nbins, rcx = hist

histogram:
    # Prologue
    pushq %rbp
    movq %rsp, %rbp
    pushq %rbx
    pushq %r12
    pushq %r13
    pushq %r14
    pushq %r15
    
    # Save arguments
    movq %rdi, %r13      # n
    movq %rsi, %r14      # data
    movq %rdx, %r12      # nbins
    movq %rcx, %r15      # hist
    
    # Initialize hist array to zero
    xorl %eax, %eax
    testq %r12, %r12
    jle .Lskip_zero      # if nbins <= 0, skip (but requirement says >= 1)
    
    leaq (%r15,%r12,8), %r11  # end pointer for hist
.Lzero_loop:
    movq $0, (%r15)
    addq $8, %r15
    cmpq %r11, %r15
    jb .Lzero_loop
    
.Lskip_zero:
    movq %rcx, %r15      # restore hist base pointer
    
    # Process data
    testq %r13, %r13
    jle .Ldone           # if n <= 0, done (but requirement says >= 1)
    
    leaq (%r14,%r13,8), %r10  # end pointer for data
    
.Ldata_loop:
    movq (%r14), %rax    # load data[i]
    movq (%r15,%rax,8), %rbx  # load hist[data[i]]
    incq %rbx            # increment
    movq %rbx, (%r15,%rax,8)  # store back
    addq $8, %r14
    cmpq %r10, %r14
    jb .Ldata_loop
    
.Ldone:
    # Epilogue
    popq %r15
    popq %r14
    popq %r13
    popq %r12
    popq %rbx
    popq %rbp
    ret
.size histogram, .-histogram
